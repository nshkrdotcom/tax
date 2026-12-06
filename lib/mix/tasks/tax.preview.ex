defmodule Mix.Tasks.Tax.Preview do
  @moduledoc "Exports illustrative frames from the same reducer used by the live workbench."
  @shortdoc "Exports model-backed illustrative frames"
  use Mix.Task
  alias Tax.Core.Preview
  alias Tax.Knowledge.Catalog

  @impl true
  def run([output]) do
    Mix.Task.run("compile", ["--warnings-as-errors"])
    document = Preview.document(Catalog.all(), Catalog.revision())
    File.write!(output, Jason.encode!(document, pretty: true) <> "\n")
  end

  def run(_), do: Mix.raise("Usage: mix tax.preview OUTPUT.json")
end
