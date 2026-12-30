defmodule NearbyBackendWeb.ConversationChannel do
  use NearbyBackendWeb, :channel

  alias NearbyBackend.Messaging

  @impl true
  def join("conversation:" <> conversation_id, _payload, socket) do
    user = socket.assigns.current_user

    case Messaging.get_conversation(user, conversation_id) do
      {:ok, _conversation} ->
        {:ok, assign(socket, :conversation_id, conversation_id)}

      {:error, :not_found} ->
        {:error, %{reason: "unauthorized"}}
    end
  end

  @impl true
  def handle_in("new_message", payload, socket) when is_map(payload) do
    user = socket.assigns.current_user

    case Messaging.send_message(user, socket.assigns.conversation_id, payload) do
      {:ok, message, status} ->
        event =
          if status == :created do
            Messaging.broadcast_message(message)
          else
            message_event(message)
          end

        {:reply, {:ok, event}, socket}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:reply, {:error, %{errors: translate_errors(changeset)}}, socket}

      {:error, :not_found} ->
        {:reply, {:error, %{reason: "unauthorized"}}, socket}

      {:error, :internal} ->
        {:reply, {:error, %{reason: "unable_to_send_message"}}, socket}
    end
  end

  def handle_in("new_message", _payload, socket) do
    {:reply, {:error, %{reason: "invalid_message"}}, socket}
  end

  @impl true
  def handle_info({:new_message, event}, socket) do
    push(socket, "new_message", event)
    {:noreply, socket}
  end

  defp message_event(message) do
    %{
      id: message.id,
      conversation_id: message.conversation_id,
      sender_id: message.sender_id,
      content: message.content,
      client_message_id: message.client_message_id,
      inserted_at: message.inserted_at
    }
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} ->
      message
    end)
  end
end
