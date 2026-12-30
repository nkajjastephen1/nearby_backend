defmodule NearbyBackend.Messaging do
  import Ecto.Query

  alias Ecto.Multi
  alias NearbyBackend.Accounts.Profile
  alias NearbyBackend.Accounts.User
  alias NearbyBackend.Messaging.Conversation
  alias NearbyBackend.Messaging.Message
  alias NearbyBackend.Repo

  def start_conversation(%User{id: user_id}, target_user_id) do
    with {:ok, target_user_id} <- cast_user_id(target_user_id),
         %User{} = target_user <- Repo.get(User, target_user_id),
         false <- user_id == target_user.id do
      [user_one_id, user_two_id] = Enum.sort([user_id, target_user.id])

      case Repo.get_by(Conversation, user_one_id: user_one_id, user_two_id: user_two_id) do
        %Conversation{} = conversation ->
          {:ok, conversation, :existing}

        nil ->
          insert_conversation(user_one_id, user_two_id)
      end
    else
      :error -> {:error, :user_not_found}
      nil -> {:error, :user_not_found}
      true -> {:error, :cannot_message_self}
    end
  end

  def list_conversations(%User{} = user, page, per_page) do
    query =
      from conversation in Conversation,
        where: conversation.user_one_id == ^user.id or conversation.user_two_id == ^user.id,
        order_by: [desc: conversation.updated_at, desc: conversation.id],
        limit: ^(per_page + 1),
        offset: ^((page - 1) * per_page)

    conversations = Repo.all(query)
    has_more = length(conversations) > per_page
    conversations = Enum.take(conversations, per_page)
    user_ids = Enum.map(conversations, &other_user_id(&1, user.id))

    participants = public_profiles(user_ids) |> Map.new(&{&1.id, &1})
    latest_messages = latest_messages(Enum.map(conversations, & &1.id))

    entries =
      Enum.map(conversations, fn conversation ->
        other_id = other_user_id(conversation, user.id)

        %{
          id: conversation.id,
          participant: Map.get(participants, other_id),
          latest_message: Map.get(latest_messages, conversation.id),
          latest_activity_at: conversation.updated_at
        }
      end)

    {:ok, entries, has_more}
  end

  def get_conversation(%User{} = user, conversation_id) do
    case member_conversation(user, conversation_id) do
      %Conversation{} = conversation ->
        other_id = other_user_id(conversation, user.id)
        participant = public_profiles([other_id]) |> List.first()

        {:ok, %{id: conversation.id, participant: participant}}

      nil ->
        {:error, :not_found}
    end
  end

  def send_message(%User{} = user, conversation_id, attrs) do
    case member_conversation(user, conversation_id) do
      %Conversation{} = conversation ->
        case find_idempotent_message(conversation.id, user.id, attrs) do
          %Message{} = existing_message ->
            {:ok, existing_message, :existing}

          nil ->
            create_message(conversation, user, attrs)
        end

      nil ->
        {:error, :not_found}
    end
  end

  def broadcast_message(%Message{} = message) do
    event = %{
      id: message.id,
      conversation_id: message.conversation_id,
      sender_id: message.sender_id,
      content: message.content,
      client_message_id: message.client_message_id,
      inserted_at: message.inserted_at
    }

    Phoenix.PubSub.broadcast(
      NearbyBackend.PubSub,
      conversation_topic(message.conversation_id),
      {:new_message, event}
    )

    event
  end

  def conversation_topic(conversation_id), do: "conversation:#{conversation_id}"

  def list_messages(%User{} = user, conversation_id, page, per_page, after_id \\ nil) do
    case member_conversation(user, conversation_id) do
      %Conversation{} = conversation ->
        with {:ok, cursor} <- message_cursor(conversation.id, after_id) do
          query =
            from message in Message,
              where: message.conversation_id == ^conversation.id,
              order_by: [asc: message.inserted_at, asc: message.id],
              limit: ^(per_page + 1),
              offset: ^if(is_nil(cursor), do: (page - 1) * per_page, else: 0)

          query =
            case cursor do
              %Message{} ->
                from message in query,
                  where:
                    message.inserted_at > ^cursor.inserted_at or
                      (message.inserted_at == ^cursor.inserted_at and message.id > ^cursor.id)

              nil ->
                query
            end

          messages = Repo.all(query)
          has_more = length(messages) > per_page
          selected_messages = Enum.take(messages, per_page)
          next_cursor = if has_more, do: List.last(selected_messages).id, else: nil

          {:ok, selected_messages, has_more, next_cursor}
        else
          :error -> {:error, :invalid_cursor}
        end

      nil ->
        {:error, :not_found}
    end
  end

  defp insert_conversation(user_one_id, user_two_id) do
    changeset =
      Conversation.changeset(%Conversation{}, %{
        user_one_id: user_one_id,
        user_two_id: user_two_id
      })

    case Repo.insert(changeset) do
      {:ok, conversation} ->
        {:ok, conversation, :created}

      {:error, changeset} ->
        case Repo.get_by(Conversation, user_one_id: user_one_id, user_two_id: user_two_id) do
          %Conversation{} = conversation -> {:ok, conversation, :existing}
          nil -> {:error, changeset}
        end
    end
  end

  defp create_message(conversation, user, attrs) do
    message_changeset =
      %Message{conversation_id: conversation.id, sender_id: user.id}
      |> Message.changeset(attrs)

    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    Multi.new()
    |> Multi.insert(:message, message_changeset)
    |> Multi.update(:conversation, Conversation.activity_changeset(conversation, now))
    |> Repo.transaction()
    |> case do
      {:ok, %{message: message}} ->
        {:ok, message, :created}

      {:error, :message, changeset, _changes} ->
        retry_idempotent_message(changeset, conversation, user)

      {:error, _step, _reason, _changes} ->
        {:error, :internal}
    end
  end

  defp retry_idempotent_message(changeset, conversation, user) do
    case Ecto.Changeset.get_field(changeset, :client_message_id) do
      nil ->
        {:error, changeset}

      client_message_id ->
        case Repo.get_by(Message,
               conversation_id: conversation.id,
               sender_id: user.id,
               client_message_id: client_message_id
             ) do
          %Message{} = message -> {:ok, message, :existing}
          nil -> {:error, changeset}
        end
    end
  end

  defp find_idempotent_message(conversation_id, sender_id, attrs) do
    client_message_id = Map.get(attrs, "client_message_id", Map.get(attrs, :client_message_id))

    with {:ok, client_message_id} <- Ecto.UUID.cast(client_message_id) do
      Repo.get_by(Message,
        conversation_id: conversation_id,
        sender_id: sender_id,
        client_message_id: client_message_id
      )
    else
      _error -> nil
    end
  end

  defp message_cursor(_conversation_id, nil), do: {:ok, nil}

  defp message_cursor(conversation_id, after_id) do
    with {:ok, id} <- Ecto.UUID.cast(after_id),
         %Message{} = message <- Repo.get_by(Message, id: id, conversation_id: conversation_id) do
      {:ok, message}
    else
      _error -> :error
    end
  end

  defp member_conversation(%User{id: user_id}, conversation_id) do
    case Ecto.UUID.cast(conversation_id) do
      {:ok, id} ->
        Repo.one(
          from conversation in Conversation,
            where: conversation.id == ^id,
            where: conversation.user_one_id == ^user_id or conversation.user_two_id == ^user_id
        )

      :error ->
        nil
    end
  end

  defp public_profiles([]), do: []

  defp public_profiles(user_ids) do
    Repo.all(
      from user in User,
        join: profile in Profile,
        on: profile.user_id == user.id,
        where: user.id in ^user_ids,
        select: %{
          id: user.id,
          username: user.username,
          display_name: profile.display_name,
          bio: profile.bio,
          avatar_url: profile.avatar_url
        }
    )
  end

  defp latest_messages([]), do: %{}

  defp latest_messages(conversation_ids) do
    Repo.all(
      from message in Message,
        where: message.conversation_id in ^conversation_ids,
        distinct: message.conversation_id,
        order_by: [
          asc: message.conversation_id,
          desc: message.inserted_at,
          desc: message.id
        ],
        select: %{
          conversation_id: message.conversation_id,
          id: message.id,
          sender_id: message.sender_id,
          content: message.content,
          client_message_id: message.client_message_id,
          inserted_at: message.inserted_at
        }
    )
    |> Map.new(&{&1.conversation_id, Map.delete(&1, :conversation_id)})
  end

  defp other_user_id(%Conversation{user_one_id: user_one_id, user_two_id: user_two_id}, user_id) do
    if user_one_id == user_id, do: user_two_id, else: user_one_id
  end

  defp cast_user_id(user_id) do
    case Ecto.UUID.cast(user_id) do
      {:ok, id} -> {:ok, id}
      :error -> :error
    end
  end
end
