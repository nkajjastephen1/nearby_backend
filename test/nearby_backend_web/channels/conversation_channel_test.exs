defmodule NearbyBackendWeb.ConversationChannelTest do
  use NearbyBackendWeb.ConnCase

  import Phoenix.ChannelTest, except: [connect: 3, push: 3]
  require Phoenix.ChannelTest

  alias NearbyBackend.Accounts
  alias NearbyBackend.Guardian
  alias NearbyBackend.Messaging
  alias NearbyBackend.Messaging.Message
  alias NearbyBackend.Repo
  alias NearbyBackendWeb.ConversationChannel
  alias NearbyBackendWeb.UserSocket

  test "socket authentication accepts valid JWTs and rejects missing, invalid and expired tokens" do
    user = create_user("socket_auth")
    {:ok, token, _claims} = Guardian.encode_and_sign(user)

    assert {:ok, socket} =
             Phoenix.ChannelTest.connect(UserSocket, %{}, connect_info: authorization(token))

    assert socket.assigns.current_user.id == user.id

    assert :error =
             Phoenix.ChannelTest.connect(UserSocket, %{}, connect_info: %{x_headers: []})

    assert :error =
             Phoenix.ChannelTest.connect(
               UserSocket,
               %{},
               connect_info: authorization("not-a-valid-token")
             )

    {:ok, expired_token, _claims} = Guardian.encode_and_sign(user, %{}, ttl: {-60, :second})

    assert :error =
             Phoenix.ChannelTest.connect(UserSocket, %{},
               connect_info: authorization(expired_token)
             )
  end

  test "participants can join while non-participants and invalid conversation IDs are rejected" do
    first_user = create_user("channel_first")
    second_user = create_user("channel_second")
    outsider = create_user("channel_outsider")
    conversation_id = create_conversation(first_user, second_user)

    first_socket = authenticated_socket(first_user)
    second_socket = authenticated_socket(second_user)

    assert {:ok, %{}, _socket} =
             subscribe_and_join(
               first_socket,
               ConversationChannel,
               "conversation:#{conversation_id}"
             )

    assert {:ok, %{}, _socket} =
             subscribe_and_join(
               second_socket,
               ConversationChannel,
               "conversation:#{conversation_id}"
             )

    assert {:error, %{reason: "unauthorized"}} =
             subscribe_and_join(
               authenticated_socket(outsider),
               ConversationChannel,
               "conversation:#{conversation_id}"
             )

    assert {:error, %{reason: "unauthorized"}} =
             subscribe_and_join(
               authenticated_socket(first_user),
               ConversationChannel,
               "conversation:not-a-uuid"
             )
  end

  test "channel message is persisted and broadcast identically to sender and recipient" do
    sender = create_user("channel_sender")
    recipient = create_user("channel_recipient")
    conversation_id = create_conversation(sender, recipient)

    {:ok, _, sender_socket} =
      subscribe_and_join(
        authenticated_socket(sender),
        ConversationChannel,
        "conversation:#{conversation_id}"
      )

    {:ok, _, _recipient_socket} =
      subscribe_and_join(
        authenticated_socket(recipient),
        ConversationChannel,
        "conversation:#{conversation_id}"
      )

    client_message_id = Ecto.UUID.generate()

    ref =
      Phoenix.ChannelTest.push(sender_socket, "new_message", %{
        content: "Realtime hello",
        client_message_id: client_message_id,
        sender_id: recipient.id
      })

    assert_reply ref, :ok, reply
    assert reply.sender_id == sender.id
    assert reply.content == "Realtime hello"
    assert reply.conversation_id == conversation_id
    assert reply.client_message_id == client_message_id

    assert_push "new_message", sender_event
    assert_push "new_message", recipient_event
    assert sender_event == reply
    assert recipient_event == reply

    assert Repo.get_by!(Message, id: reply.id).content == "Realtime hello"

    assert {:ok, [persisted_message], false, nil} =
             Messaging.list_messages(sender, conversation_id, 1, 20)

    assert persisted_message.id == reply.id
  end

  test "invalid channel messages are not persisted or broadcast" do
    sender = create_user("channel_invalid_sender")
    recipient = create_user("channel_invalid_recipient")
    conversation_id = create_conversation(sender, recipient)

    {:ok, _, socket} =
      subscribe_and_join(
        authenticated_socket(sender),
        ConversationChannel,
        "conversation:#{conversation_id}"
      )

    ref =
      Phoenix.ChannelTest.push(socket, "new_message", %{
        content: "  ",
        client_message_id: Ecto.UUID.generate()
      })

    assert_reply ref, :error, %{errors: %{content: [_message]}}
    refute_push "new_message", _event
    assert Repo.aggregate(Message, :count) == 0
  end

  test "REST message sends are broadcast to joined channel subscribers" do
    sender = create_user("rest_broadcast_sender")
    recipient = create_user("rest_broadcast_recipient")
    conversation_id = create_conversation(sender, recipient)

    {:ok, _, _socket} =
      subscribe_and_join(
        authenticated_socket(recipient),
        ConversationChannel,
        "conversation:#{conversation_id}"
      )

    response =
      auth_conn(sender)
      |> post("/api/conversations/#{conversation_id}/messages", %{
        content: "Sent over REST",
        client_message_id: Ecto.UUID.generate()
      })
      |> json_response(201)

    assert_push "new_message", event
    assert event.id == response["data"]["id"]
    assert event.content == "Sent over REST"
  end

  defp create_conversation(first_user, second_user) do
    {:ok, conversation, :created} = Messaging.start_conversation(first_user, second_user.id)
    conversation.id
  end

  defp create_user(suffix) do
    {:ok, user} =
      Accounts.register_user(%{
        username: "sock_#{suffix}",
        email: "#{suffix}@example.com",
        password: "a-very-secure-password",
        date_of_birth: ~D[1997-05-10]
      })

    user
  end

  defp authenticated_socket(user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)

    {:ok, socket} =
      Phoenix.ChannelTest.connect(UserSocket, %{}, connect_info: authorization(token))

    socket
  end

  defp authorization(token) do
    %{x_headers: [{"authorization", "Bearer #{token}"}]}
  end

  defp auth_conn(user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    Plug.Conn.put_req_header(Phoenix.ConnTest.build_conn(), "authorization", "Bearer #{token}")
  end
end
