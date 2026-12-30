defmodule NearbyBackendWeb.UserSocket do
  use Phoenix.Socket

  channel "conversation:*", NearbyBackendWeb.ConversationChannel

  @impl true
  def connect(_params, socket, connect_info) do
    with token when is_binary(token) <- bearer_token(connect_info[:x_headers]),
         {:ok, claims} <- NearbyBackend.Guardian.decode_and_verify(token),
         {:ok, user} <- NearbyBackend.Guardian.resource_from_claims(claims) do
      {:ok, assign(socket, :current_user, user)}
    else
      _error -> :error
    end
  end

  @impl true
  def id(_socket), do: nil

  defp bearer_token(headers) when is_list(headers) do
    Enum.find_value(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        if String.downcase(name) == "authorization" do
          case String.split(value, " ", parts: 2) do
            [scheme, token] when is_binary(token) and token != "" ->
              if String.downcase(scheme) == "bearer", do: token

            _other ->
              nil
          end
        end

      _header ->
        nil
    end)
  end

  defp bearer_token(_headers), do: nil
end
