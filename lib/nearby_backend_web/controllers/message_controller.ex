defmodule NearbyBackendWeb.MessageController do
  use NearbyBackendWeb, :controller

  alias NearbyBackend.Messaging
  alias NearbyBackend.Messaging.Message

  def create(conn, %{"conversation_id" => conversation_id} = params) do
    user = NearbyBackend.Guardian.Plug.current_resource(conn)

    case Messaging.send_message(user, conversation_id, params) do
      {:ok, message, :created} ->
        Messaging.broadcast_message(message)

        conn
        |> put_status(:created)
        |> json(%{data: message_data(message)})

      {:ok, message, :existing} ->
        json(conn, %{data: message_data(message)})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: translate_errors(changeset)})

      {:error, :not_found} ->
        not_found(conn)

      {:error, :internal} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Unable to send message"})
    end
  end

  def create(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid message request"})
  end

  def index(conn, %{"conversation_id" => conversation_id} = params) do
    with {:ok, page} <- parse_positive_integer(params["page"], 1),
         {:ok, per_page} <- parse_positive_integer(params["per_page"], 20),
         true <- per_page <= 100 do
      user = NearbyBackend.Guardian.Plug.current_resource(conn)

      case Messaging.list_messages(user, conversation_id, page, per_page, params["after"]) do
        {:ok, messages, has_more, next_cursor} ->
          json(conn, %{
            data: Enum.map(messages, &message_data/1),
            meta: %{page: page, per_page: per_page, has_more: has_more, next_cursor: next_cursor}
          })

        {:error, :not_found} ->
          not_found(conn)

        {:error, :invalid_cursor} ->
          conn
          |> put_status(:unprocessable_entity)
          |> json(%{error: "Invalid message cursor"})
      end
    else
      _error -> invalid_pagination(conn)
    end
  end

  def index(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid message request"})
  end

  defp message_data(%Message{} = message) do
    %{
      id: message.id,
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
