defmodule NearbyBackendWeb.HealthControllerTest do
  use NearbyBackendWeb.ConnCase

  describe "GET /api/health" do
    test "returns the application health status", %{conn: conn} do
      conn = get(conn, "/api/health")

      assert json_response(conn, 200) == %{
               "status" => "ok",
               "application" => "Nearby"
             }
    end
  end
end
