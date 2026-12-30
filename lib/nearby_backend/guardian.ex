defmodule NearbyBackend.Guardian do
  use Guardian, otp_app: :nearby_backend

  alias NearbyBackend.Accounts

  @impl Guardian
  def subject_for_token(user, _claims), do: {:ok, to_string(user.id)}

  @impl Guardian
  def resource_from_claims(%{"sub" => user_id}) do
    case Accounts.get_user(user_id) do
      nil -> {:error, :resource_not_found}
      user -> {:ok, user}
    end
  end

  def resource_from_claims(_claims), do: {:error, :resource_not_found}
end
