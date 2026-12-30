defmodule NearbyBackendWeb.ConversationController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Messaging

  def create(conn, %{"user_id" => target_user_id}) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Messaging.start_conversation(user, target_user_id) do
      {:ok, conversation, :created} ->
        conn
        |> put_status(:created)
        |> json(%{data: %{id: conversation.id}})

      {:ok, conversation, :existing} ->
        json(conn, %{data: %{id: conversation.id}})

      {:error, :cannot_message_self} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Cannot start a conversation with yourself"})

      {:error, :user_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "User not found"})

      {:error, %Ecto.Changeset{}} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Unable to create conversation"})
    end
  end

  def create(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid conversation request"})
  end

  def index(conn, params) do
    with {:ok, page} <- parse_positive_integer(params["page"], 1),
         {:ok, per_page} <- parse_positive_integer(params["per_page"], 20),
         true <- per_page <= 100 do
      user = NearbyBackend.Guardian.Plug.current_resource(conn)
      {:ok, conversations, has_more} = Messaging.list_conversations(user, page, per_page)

      json(conn, %{
        data: conversations,
        meta: %{page: page, per_page: per_page, has_more: has_more}
      })
    else
      _error -> invalid_pagination(conn)
    end
  end

  def show(conn, %{"id" => id}) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Messaging.get_conversation(user, id) do
      {:ok, conversation} -> json(conn, %{data: conversation})
      {:error, :not_found} -> not_found(conn)
    end
  end

  defp parse_positive_integer(nil, default), do: {:ok, default}

  defp parse_positive_integer(value, _default) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer > 0 -> {:ok, integer}
      _ -> :error
    end
  end

  defp parse_positive_integer(_value, _default), do: :error

  defp invalid_pagination(conn) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{error: "Invalid pagination parameters"})
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{error: "Conversation not found"})
  end
end
