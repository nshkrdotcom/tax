defmodule Mix.Tasks.Tax.Catalog do
  @shortdoc "Lists curated mechanisms or searches their vocabulary"
  use Mix.Task
  @impl true
  def run(args) do
    Mix.Task.run("app.start")
    cards = Tax.Knowledge.Catalog.search(Enum.join(args, " "))
    Enum.each(cards, fn c -> Mix.shell().info("#{c["id"]}\t#{c["title"]}\t#{c["runtime"]}") end)
  end
end
