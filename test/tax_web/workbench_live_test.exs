defmodule TaxWeb.WorkbenchLiveTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  @endpoint TaxWeb.Endpoint

  test "mounts a mechanism and accepts curated scenario navigation" do
    {:ok, view, _html} = live(build_conn(), "/mechanisms/admission")
    assert has_element?(view, "#tax-workbench")
    render_hook(view, "tax", %{"action" => "scenario", "id" => "identity"})
    render_hook(view, "tax", %{"action" => "seek", "index" => 2})
    assert has_element?(view, "#tax-workbench")
    render_hook(view, "tax", %{"action" => "select", "id" => "raft"})
    assert_patch(view, "/mechanisms/raft")
  end

  test "unknown identifiers and actions do not dispatch arbitrary code" do
    {:ok, view, _} = live(build_conn(), "/")
    render_hook(view, "tax", %{"action" => "select", "id" => "not-in-catalog"})
    render_hook(view, "tax", %{"action" => "shell", "command" => "not executable"})
    assert has_element?(view, "#tax-workbench")
  end
end
