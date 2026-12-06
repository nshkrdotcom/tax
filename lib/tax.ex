defmodule Tax do
  @moduledoc """
  A local-first workbench for describing machinery and inspecting evidence.
  The catalog is a curated specification, not a recovered program proof.
  """
  defdelegate mechanisms(), to: Tax.Knowledge.Catalog, as: :all
end
