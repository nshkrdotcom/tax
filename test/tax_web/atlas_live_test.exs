defmodule TaxWeb.AtlasLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  @endpoint TaxWeb.Endpoint

  test "atlas routes mount independently of the original workbench" do
    for path <- [
          "/",
          "/atlas",
          "/atlas/runtime",
          "/atlas/runtime/runtime.ledger",
          "/atlas/sources",
          "/atlas/templates",
          "/atlas/coverage",
          "/atlas/missing"
        ] do
      {:ok, view, _} = live(build_conn(), path)
      assert has_element?(view, "#tax-atlas")
    end

    {:ok, view, _} = live(build_conn(), "/mechanisms/admission")
    assert has_element?(view, "#tax-workbench")
  end

  test "fixture mode cannot execute a lab request" do
    {:ok, view, _} = live(build_conn(), "/atlas/lab/lab.controller?mode=fixture")
    render_hook(view, "atlas", %{"action" => "atlas_command", "request" => %{}})
    assert has_element?(view, "#tax-atlas")
  end
end
