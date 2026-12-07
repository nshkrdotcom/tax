defmodule TaxWeb.VisualizationTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  @endpoint TaxWeb.Endpoint

  @machines ~w(otp-execution-boundary beam-execution-boundary-stack raft paxos two-phase-commit)

  test "landing page features the full static cinema, with shared section navigation" do
    html = build_conn() |> get("/") |> html_response(200)
    assert html =~ ~s(src="/visualization-assets/00211.html")
    assert html =~ ~s(sandbox="allow-scripts allow-downloads")
    assert html =~ ~s(href="/visualizations")
    assert html =~ ~s(href="/atlas")
    assert html =~ ~s(href="/mechanisms/admission")
    refute html =~ ~s(id="tax-atlas")
  end

  test "five machine tabs have bookmarkable routes and load the selected document" do
    index = build_conn() |> get("/visualizations") |> html_response(200)
    assert index =~ ~s(src="/visualization-assets/otp-execution-boundary.html")

    for machine <- @machines do
      html = build_conn() |> get("/visualizations/" <> machine) |> html_response(200)
      assert html =~ ~s(src="/visualization-assets/#{machine}.html")
      assert html =~ "Illustrative"

      for tab <- @machines do
        assert html =~ ~s(href="/visualizations/#{tab}")
      end
    end
  end

  test "all standalone HTML documents are served byte-for-byte by Plug.Static" do
    for name <- ["00211" | @machines] do
      path = "priv/static/visualization-assets/#{name}.html"
      conn = get(build_conn(), "/visualization-assets/#{name}.html")
      assert response(conn, 200) == File.read!(Application.app_dir(:tax, path))
      assert [type] = Plug.Conn.get_resp_header(conn, "content-type")
      assert String.starts_with?(type, "text/html")
    end
  end

  test "invalid machine redirects to the default and old atlas query links still resolve" do
    assert redirected_to(get(build_conn(), "/visualizations/missing")) == "/visualizations"

    assert redirected_to(get(build_conn(), "/?mode=fixture&lens=supervision")) ==
             "/atlas?mode=fixture&lens=supervision"
  end

  test "shared section navigation remains on both dynamic experiences" do
    for path <- ["/atlas", "/mechanisms/admission"] do
      html = build_conn() |> get(path) |> html_response(200)
      assert html =~ ~s(aria-label="Tax sections")
      assert html =~ ~s(href="/")
      assert html =~ ~s(href="/visualizations")
    end
  end
end
