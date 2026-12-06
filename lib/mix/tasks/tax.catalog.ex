defmodule Mix.Tasks.Tax.Catalog do
  @moduledoc "Lists curated mechanisms or searches their vocabulary."
  @shortdoc "Lists curated mechanisms or searches their vocabulary"
  use Mix.Task

  alias Tax.Knowledge.Catalog

  @impl true
  def run(args) do
    Mix.Task.run("app.start")
    cards = Catalog.search(Enum.join(args, " "))
    Enum.each(cards, fn c -> Mix.shell().info("#{c["id"]}\t#{c["title"]}\t#{c["runtime"]}") end)
  end
end
