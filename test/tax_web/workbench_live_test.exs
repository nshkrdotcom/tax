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

  test "live hook clamps seek and rejects obsolete review and invalid input" do
    {:ok, view, _html} = live(build_conn(), "/mechanisms/admission")
    render_hook(view, "tax", %{"action" => "seek", "index" => -100})
    assert_push_event(view, "tax:state", %{session: %{cursor: 0}})
    render_hook(view, "tax", %{"action" => "seek", "index" => 100})
    assert_push_event(view, "tax:state", %{session: %{cursor: 5}})

    inputs = %{"capacity" => 1, "actions" => [%{"op" => "acquire", "key" => "A"}]}
    render_hook(view, "tax", %{"action" => "configure", "inputs" => inputs})
    assert_push_event(view, "tax:state", %{session: %{inputs: %{capacity: 1}}})
    render_hook(view, "tax", %{"action" => "configure", "inputs" => %{inputs | "capacity" => 5}})
    assert_push_event(view, "tax:state", %{session: %{inputs: %{capacity: 1}}, status: status})
    assert status =~ "Capacity"

    render_hook(view, "tax", %{
      "action" => "review",
      "id" => "obsolete",
      "revision" => "obsolete",
      "decision" => "accepted",
      "note" => ""
    })

    assert_push_event(view, "tax:state", %{status: "Invalid review or stale revision"})
  end
end
