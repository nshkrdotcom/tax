defmodule Tax.Core.Projection do
  @moduledoc "Pure presentation boundary. No PID, ref, process handle, or filesystem access leaves this function."
  alias Tax.Knowledge.{Catalog, Discovery}

  # The catalog and observations have already been normalized by trusted adapters.
  @spec workbench([map()], map(), map()) :: map()
  def workbench(catalog, session, context) do
    %{
      schema_version: "1.0.0",
      catalog: catalog,
      session: session,
      session_id: Map.get(context, :live_id),
      mode: context.mode,
      run: context.run,
      busy: not is_nil(context.task),
      status: context.status,
      input_validation: Map.get(context, :input_validation),
      check: context.check,
      observation: context.observation,
      run_observation: Map.get(context, :run_observation, context.observation),
      manifest: Map.get(context, :manifest),
      discovery: Discovery.view(Map.get(context, :reviews, %{})),
      revision: Catalog.revision(),
      preview: false
    }
  end
end
