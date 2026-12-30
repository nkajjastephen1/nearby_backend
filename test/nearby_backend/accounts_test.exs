defmodule NearbyBackend.AccountsTest do
  use NearbyBackend.DataCase

  alias NearbyBackend.Accounts

  @valid_attrs %{
    username: "stephen_29",
    email: "stephen@example.com",
    password: "a-very-secure-password",
    date_of_birth: ~D[1997-05-10]
  }

  describe "register_user/1" do
    test "registers a user with valid details" do
      assert {:ok, user} = Accounts.register_user(@valid_attrs)

      assert user.username == "stephen_29"
      assert user.email == "stephen@example.com"
      assert user.password_hash
      assert user.date_of_birth == ~D[1997-05-10]
      assert user.email_verified_at == nil
      assert Accounts.get_user_profile(user).display_name == "stephen_29"
    end

    test "rejects duplicate usernames regardless of case" do
      assert {:ok, _user} = Accounts.register_user(@valid_attrs)

      attrs = %{@valid_attrs | username: "STEPHEN_29", email: "another@example.com"}

      assert {:error, changeset} = Accounts.register_user(attrs)
      assert errors_on(changeset).username
    end

    test "rejects duplicate emails regardless of case" do
      assert {:ok, _user} = Accounts.register_user(@valid_attrs)

      attrs = %{@valid_attrs | username: "another_user", email: "STEPHEN@EXAMPLE.COM"}

      assert {:error, changeset} = Accounts.register_user(attrs)
      assert errors_on(changeset).email
    end
  end
end
