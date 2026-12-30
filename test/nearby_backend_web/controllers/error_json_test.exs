defmodule NearbyBackendWeb.ErrorJSONTest do
  use NearbyBackendWeb.ConnCase, async: true

  test "renders 404" do
    assert NearbyBackendWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert NearbyBackendWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
