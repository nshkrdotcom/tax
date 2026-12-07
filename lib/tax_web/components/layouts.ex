defmodule TaxWeb.Layouts do
  use Phoenix.Component

  def root(assigns) do
    path = assigns.conn.request_path

    section =
      cond do
        String.starts_with?(path, "/atlas") -> :atlas
        String.starts_with?(path, "/mechanisms") -> :workbench
        String.starts_with?(path, "/visualizations") -> :machines
        true -> :cinema
      end

    assigns = Map.put(assigns, :section, section)

    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <title>Tax — {section_title(@section)}</title>
        <link rel="icon" href="/assets/tax.svg" type="image/svg+xml" />
        <link rel="stylesheet" href="/assets/app.css" />
        <script
          :if={@section in [:atlas, :workbench]}
          defer
          phx-track-static
          type="text/javascript"
          src="/assets/app.js"
        >
        </script>
      </head>
      <body class="tax-shell">
        <nav class="tax-section-nav" aria-label="Tax sections">
          <a class="tax-section-brand" href="/" aria-label="Tax home">
            <img src="/assets/tax.svg" alt="" /> Tax
          </a>
          <a href="/" aria-current={if(@section == :cinema, do: "page")}>00211 Cinema</a>
          <a href="/visualizations" aria-current={if(@section == :machines, do: "page")}>
            Machine visualizations
          </a>
          <a href="/atlas" aria-current={if(@section == :atlas, do: "page")}>Live atlas</a>
          <a href="/mechanisms/admission" aria-current={if(@section == :workbench, do: "page")}>
            Workbench
          </a>
        </nav>
        {@inner_content}
      </body>
    </html>
    """
  end

  defp section_title(:cinema), do: "00211 Execution Cinema"
  defp section_title(:machines), do: "Machine visualizations"
  defp section_title(:atlas), do: "Living codebase atlas"
  defp section_title(:workbench), do: "Machinery workbench"
end
