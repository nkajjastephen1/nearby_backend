defmodule NearbyBackend.Accounts.UserTest do
  use NearbyBackend.DataCase, async: true

  alias NearbyBackend.Accounts.User

  describe "registration_changeset/2" do
    @valid_attrs %{
      username: "stephen_29",
      email: "stephen@example.com",
      password: "a-very-secure-password",
      date_of_birth: ~D[1997-05-10]
    }

    test "accepts valid registration details" do
      changeset = User.registration_changeset(%User{}, @valid_attrs)

      assert changeset.valid?
      assert changeset.changes.username == "stephen_29"
      assert changeset.changes.email == "stephen@example.com"
      assert changeset.changes.password_hash
      refute Map.has_key?(changeset.changes, :password)
    end

    test "normalizes username and email to lowercase" do
      attrs = %{
        @valid_attrs
        | username: "Stephen_29",
          email: "STEPHEN@EXAMPLE.COM"
      }

      changeset = User.registration_changeset(%User{}, attrs)

      assert changeset.changes.username == "stephen_29"
      assert changeset.changes.email == "stephen@example.com"
    end

    test "rejects invalid email addresses" do
      attrs = %{@valid_attrs | email: "not-an-email"}

      changeset = User.registration_changeset(%User{}, attrs)

      refute changeset.valid?
      assert "has invalid format" in errors_on(changeset).email
    end

    test "rejects passwords shorter than 12 characters" do
      attrs = %{@valid_attrs | password: "short"}

      changeset = User.registration_changeset(%User{}, attrs)

      refute changeset.valid?
      assert errors_on(changeset).password
    end

    test "rejects usernames shorter than 3 characters" do
      attrs = %{@valid_attrs | username: "ab"}

      changeset = User.registration_changeset(%User{}, attrs)

      refute changeset.valid?
      assert errors_on(changeset).username
    end

    test "rejects missing required fields" do
      changeset = User.registration_changeset(%User{}, %{})

      refute changeset.valid?

      errors = errors_on(changeset)

      assert errors.username
      assert errors.email
      assert errors.password
      assert errors.date_of_birth
    end
  end
end
