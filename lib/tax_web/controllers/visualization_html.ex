defmodule TaxWeb.VisualizationHTML do
  @moduledoc false
  use Phoenix.Component

  def show(assigns) do
    ~H"""
    <main class="tax-visualization" aria-label={@selected.label}>
      <div :if={@tabs != []} class="tax-visualization-toolbar">
        <nav class="tax-visualization-tabs" aria-label="Machine visualizations">
          <a
            :for={tab <- @tabs}
            href={"/visualizations/" <> tab.id}
            aria-current={if(tab.id == @selected.id, do: "page")}
          >
            {tab.label}
          </a>
        </nav>
        <span class="tax-visualization-note">Illustrative · not live runtime evidence</span>
      </div>
      <iframe
        id="tax-visualization-frame"
        src={"/visualization-assets/" <> @selected.file}
        title={@selected.label}
        sandbox="allow-scripts allow-downloads"
        allow="clipboard-write"
        referrerpolicy="no-referrer"
      ></iframe>
    </main>
    """
  end
end
