defmodule Tax.Core.Projection do
  @moduledoc "Pure presentation boundary. No PID, ref, process handle, or filesystem access leaves this function."
  # The catalog and observations have already been normalized by trusted adapters.
  @spec workbench([map()], map(), map()) :: map()
  def workbench(catalog, session, context) do
    %{
      schema_version: "1.0.0",
      catalog: catalog,
      session: session,
      mode: context.mode,
      run: context.run,
      busy: not is_nil(context.task),
      status: context.status,
      check: context.check,
      observation: context.observation,
      revision: "curated-spike-v1",
      preview: false
    }
  end
end
