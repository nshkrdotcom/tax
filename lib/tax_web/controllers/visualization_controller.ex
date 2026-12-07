defmodule TaxWeb.VisualizationController do
  @moduledoc "Serves the supplied standalone visualizations without a LiveView session."
  use Phoenix.Controller, formats: [:html]

  @machines [
    %{
      id: "otp-execution-boundary",
      label: "OTP execution boundary",
      file: "otp-execution-boundary.html"
    },
    %{
      id: "beam-execution-boundary-stack",
      label: "BEAM boundary stack",
      file: "beam-execution-boundary-stack.html"
    },
    %{id: "raft", label: "Raft", file: "raft.html"},
    %{id: "paxos", label: "Paxos", file: "paxos.html"},
    %{id: "two-phase-commit", label: "Two-phase commit (2PC)", file: "two-phase-commit.html"}
  ]

  def cinema(conn, params) do
    # Older atlas permalinks used the root with a query string. Keep their context.
    if Enum.any?(
         ~w(mode lens run epoch pos fixture fixture_pos focus inc),
         &Map.has_key?(params, &1)
       ) do
      redirect(conn, to: "/atlas?" <> conn.query_string)
    else
      show(conn, [], %{
        id: "00211",
        label: "00211 execution cinema and supervision",
        file: "00211.html"
      })
    end
  end

  def machines(conn, params) do
    id = Map.get(params, "machine", hd(@machines).id)

    case Enum.find(@machines, &(&1.id == id)) do
      nil -> redirect(conn, to: "/visualizations")
      machine -> show(conn, @machines, machine)
    end
  end

  defp show(conn, tabs, selected) do
    conn
    |> put_layout(false)
    |> put_view(html: TaxWeb.VisualizationHTML)
    |> render(:show, tabs: tabs, selected: selected)
  end
end
