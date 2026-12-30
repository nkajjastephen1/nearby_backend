defmodule NearbyBackendWeb.MessagingControllerTest do
  use NearbyBackendWeb.ConnCase

  alias NearbyBackend.Accounts
  alias NearbyBackend.Guardian
  alias NearbyBackend.Messaging
  alias NearbyBackend.Messaging.Conversation
  alias NearbyBackend.Repo

  test "starts a conversation and returns it for duplicate requests in either order" do
    first_user = create_user("first")
    second_user = create_user("second")

    response =
      auth_conn(first_user)
      |> post("/api/conversations", %{user_id: second_user.id})
      |> json_response(201)

    conversation_id = response["data"]["id"]

    duplicate_response =
      auth_conn(second_user)
      |> post("/api/conversations", %{user_id: first_user.id})
      |> json_response(200)

    assert duplicate_response["data"]["id"] == conversation_id
    assert Repo.aggregate(Conversation, :count) == 1
  end

  test "rejects starting a conversation with oneself or a missing user" do
    user = create_user("self")

    self_response =
      auth_conn(user)
      |> post("/api/conversations", %{user_id: user.id})
      |> json_response(422)

    assert self_response["error"] == "Cannot start a conversation with yourself"

    missing_response =
      auth_conn(user)
      |> post("/api/conversations", %{user_id: Ecto.UUID.generate()})
      |> json_response(404)

    assert missing_response["error"] == "User not found"
  end

  test "concurrent conversation starts do not create duplicate pairs" do
    first_user = create_user("concurrent_first")
    second_user = create_user("concurrent_second")

    results =
      Task.async_stream(
        [first_user, second_user],
        fn user ->
          Messaging.start_conversation(
            user,
            if(user.id == first_user.id, do: second_user.id, else: first_user.id)
          )
        end,
        max_concurrency: 2,
        timeout: 10_000
      )
      |> Enum.to_list()

    assert Enum.all?(results, &match?({:ok, {:ok, %Conversation{}, _status}}, &1))
    assert Repo.aggregate(Conversation, :count) == 1
  end

  test "both participants can retrieve a conversation and a non-member cannot" do
    first_user = create_user("member_first")
    second_user = create_user("member_second")
    outsider = create_user("conversation_outsider")
    conversation_id = start_conversation(first_user, second_user)

    first_response =
      auth_conn(first_user)
      |> get("/api/conversations/#{conversation_id}")
      |> json_response(200)

    second_response =
      auth_conn(second_user)
      |> get("/api/conversations/#{conversation_id}")
      |> json_response(200)

    assert first_response["data"]["participant"]["id"] == second_user.id
    assert second_response["data"]["participant"]["id"] == first_user.id
    refute Map.has_key?(first_response["data"]["participant"], "email")

    outsider_response =
      auth_conn(outsider)
      |> get("/api/conversations/#{conversation_id}")
      |> json_response(404)

    assert outsider_response["error"] == "Conversation not found"
  end

  test "a participant sends a trimmed message and sender ID comes from authentication" do
    sender = create_user("sender")
    recipient = create_user("recipient")
    conversation_id = start_conversation(sender, recipient)

    response =
      auth_conn(sender)
      |> post("/api/conversations/#{conversation_id}/messages", %{
        content: "  Hello there  ",
        client_message_id: Ecto.UUID.generate(),
        sender_id: recipient.id
      })
      |> json_response(201)

    assert response["data"]["sender_id"] == sender.id
    assert response["data"]["content"] == "Hello there"
    assert response["data"]["id"]
    assert response["data"]["inserted_at"]
  end

  test "rejects empty, whitespace-only, and oversized messages" do
    sender = create_user("invalid_sender")
    recipient = create_user("invalid_recipient")
    conversation_id = start_conversation(sender, recipient)

    for content <- ["", "   \n\t", String.duplicate("x", 5_001)] do
      response =
        auth_conn(sender)
        |> post("/api/conversations/#{conversation_id}/messages", %{content: content})

      assert response.status == 422
      assert json_response(response, 422)["errors"]["content"]
    end
  end

  test "non-participants cannot send or retrieve messages" do
    first_user = create_user("message_first")
    second_user = create_user("message_second")
    outsider = create_user("message_outsider")
    conversation_id = start_conversation(first_user, second_user)

    sent =
      auth_conn(first_user)
      |> post("/api/conversations/#{conversation_id}/messages", %{
        content: "Visible to members",
        client_message_id: Ecto.UUID.generate()
      })
      |> json_response(201)

    send_response =
      auth_conn(outsider)
      |> post("/api/conversations/#{conversation_id}/messages", %{content: "Not allowed"})
      |> json_response(404)

    messages_response =
      auth_conn(outsider)
      |> get("/api/conversations/#{conversation_id}/messages")
      |> json_response(404)

    assert send_response["error"] == "Conversation not found"
    assert messages_response["error"] == "Conversation not found"

    assert auth_conn(second_user)
           |> get("/api/conversations/#{conversation_id}/messages")
           |> json_response(200)
           |> Map.fetch!("data") == [
             %{
               "id" => sent["data"]["id"],
               "sender_id" => first_user.id,
               "content" => "Visible to members",
               "client_message_id" => sent["data"]["client_message_id"],
               "inserted_at" => sent["data"]["inserted_at"]
             }
           ]
  end

  test "message pages are chronological and do not repeat messages" do
    first_user = create_user("page_first")
    second_user = create_user("page_second")
    conversation_id = start_conversation(first_user, second_user)

    message_ids =
      for content <- ["first", "second", "third"] do
        response =
          auth_conn(first_user)
          |> post("/api/conversations/#{conversation_id}/messages", %{
            content: content,
            client_message_id: Ecto.UUID.generate()
          })
          |> json_response(201)

        response["data"]["id"]
      end

    first_page =
      auth_conn(second_user)
      |> get("/api/conversations/#{conversation_id}/messages?per_page=2")
      |> json_response(200)

    second_page =
      auth_conn(second_user)
      |> get("/api/conversations/#{conversation_id}/messages?page=2&per_page=2")
      |> json_response(200)

    assert Enum.map(first_page["data"], & &1["id"]) == Enum.take(message_ids, 2)
    assert Enum.map(second_page["data"], & &1["id"]) == [List.last(message_ids)]
    assert first_page["meta"]["has_more"]
    refute second_page["meta"]["has_more"]

    after_cursor =
      auth_conn(second_user)
      |> get(
        "/api/conversations/#{conversation_id}/messages?after=#{List.first(message_ids)}&per_page=2"
      )
      |> json_response(200)

    assert Enum.map(after_cursor["data"], & &1["id"]) == Enum.drop(message_ids, 1)
  end

  test "client message IDs make retries idempotent" do
    sender = create_user("idempotent_sender")
    recipient = create_user("idempotent_recipient")
    conversation_id = start_conversation(sender, recipient)
    client_message_id = Ecto.UUID.generate()
    payload = %{content: "Retry safely", client_message_id: client_message_id}

    first_response =
      auth_conn(sender)
      |> post("/api/conversations/#{conversation_id}/messages", payload)
      |> json_response(201)

    retry_response =
      auth_conn(sender)
      |> post("/api/conversations/#{conversation_id}/messages", payload)
      |> json_response(200)

    assert first_response["data"]["id"] == retry_response["data"]["id"]
    assert Repo.aggregate(NearbyBackend.Messaging.Message, :count) == 1
  end

  test "conversation listing is private, paginated and includes latest activity" do
    user = create_user("list_owner")
    other_one = create_user("list_other_one")
    other_two = create_user("list_other_two")
    outsider = create_user("list_outsider")

    first_conversation_id = start_conversation(user, other_one)
    second_conversation_id = start_conversation(user, other_two)

    auth_conn(user)
    |> post("/api/conversations/#{first_conversation_id}/messages", %{
      content: "First latest",
      client_message_id: Ecto.UUID.generate()
    })
    |> json_response(201)

    latest_response =
      auth_conn(user)
      |> post("/api/conversations/#{second_conversation_id}/messages", %{
        content: "Second latest",
        client_message_id: Ecto.UUID.generate()
      })
      |> json_response(201)

    first_page =
      auth_conn(user)
      |> get("/api/conversations?per_page=1")
      |> json_response(200)

    second_page =
      auth_conn(user)
      |> get("/api/conversations?page=2&per_page=1")
      |> json_response(200)

    assert hd(first_page["data"])["id"] == second_conversation_id
    assert hd(first_page["data"])["latest_message"]["content"] == "Second latest"
    assert hd(first_page["data"])["latest_message"]["id"] == latest_response["data"]["id"]
    assert hd(first_page["data"])["participant"]["id"] == other_two.id
    refute Map.has_key?(hd(first_page["data"])["participant"], "email")
    assert hd(second_page["data"])["id"] == first_conversation_id
    assert first_page["meta"]["has_more"]
    refute second_page["meta"]["has_more"]

    outsider_list =
      auth_conn(outsider)
      |> get("/api/conversations")
      |> json_response(200)

    assert outsider_list["data"] == []
  end

  test "all messaging endpoints require authentication" do
    conn = Phoenix.ConnTest.build_conn()

    assert get(conn, "/api/conversations").status == 401

    assert post(Phoenix.ConnTest.build_conn(), "/api/conversations", %{
             user_id: Ecto.UUID.generate()
           }).status == 401

    assert get(Phoenix.ConnTest.build_conn(), "/api/conversations/#{Ecto.UUID.generate()}").status ==
             401

    assert get(
             Phoenix.ConnTest.build_conn(),
             "/api/conversations/#{Ecto.UUID.generate()}/messages"
           ).status ==
             401

    assert post(
             Phoenix.ConnTest.build_conn(),
             "/api/conversations/#{Ecto.UUID.generate()}/messages",
             %{
               content: "Hello"
             }
           ).status == 401
  end

  defp start_conversation(first_user, second_user) do
    auth_conn(first_user)
    |> post("/api/conversations", %{user_id: second_user.id})
    |> json_response(201)
    |> get_in(["data", "id"])
  end

  defp create_user(suffix) do
    {:ok, user} =
      Accounts.register_user(%{
        username: "msg_#{suffix}",
        email: "#{suffix}@example.com",
        password: "a-very-secure-password",
        date_of_birth: ~D[1997-05-10]
      })

    user
  end

  defp auth_conn(user) do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    Plug.Conn.put_req_header(Phoenix.ConnTest.build_conn(), "authorization", "Bearer #{token}")
  end
end
