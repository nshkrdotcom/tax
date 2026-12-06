defmodule Mix.Tasks.Tax.Run do
  @moduledoc "Runs an allowlisted fixture, optionally with a finite input JSON file."
  @shortdoc "Runs an allowlisted real fixture and prints a manifest"
  use Mix.Task

  alias Tax.Core.Session
  alias Tax.Knowledge.Catalog
  alias Tax.Runtime.{Experiments, Journal, Observe, Run}

  @impl true
  def run([id | rest]) do
    Mix.Task.run("app.start")
    card = Catalog.get(id) || Mix.raise("Unknown mechanism")
    unless Experiments.runnable?(id), do: Mix.raise("No runtime adapter")
    {rest, output} = output_option(rest)
    session = session(card, rest)
    run = Observe.run_id()
    manifest = Run.manifest(session, run, Run.epoch())
    {{result, message}, comparisons, capture} = Run.execute(session, run)
    status = if result == :ok, do: "completed", else: "failed"
    manifest = Run.finish(manifest, status, message, Run.epoch(), comparisons, capture)
    observation = read_observation(id, run)
    manifest = Run.note_observation(manifest, observation, %{events: []})
    json = Jason.encode!(%{manifest: manifest, observation: observation}, pretty: true)

    if output do
      case File.write(output, json <> "\n", [:exclusive]) do
        :ok ->
          Mix.shell().info("Run #{status}: #{message}; exported to #{output}")

        {:error, reason} ->
          Mix.raise("Cannot write new output file: #{:file.format_error(reason)}")
      end
    else
      Mix.shell().info(json)
    end

    if result != :ok, do: Mix.raise("Experiment failed: #{message}")
  end

  def run(_),
    do: Mix.raise("Usage: mix tax.run ID [SCENARIO | --inputs FILE] [--output NEW_FILE]")

  defp output_option(args) do
    case Enum.reverse(args) do
      [path, "--output" | reversed] -> {Enum.reverse(reversed), path}
      _ -> {args, nil}
    end
  end

  defp read_observation(id, run) do
    Journal.read(id, run)
  catch
    :exit, _ -> %{epoch: nil, head: 0, retained: 0, evicted: 0, events: [], unavailable: true}
  end

  defp session(card, []), do: Session.new(card)

  defp session(card, ["--inputs", path]) do
    with {:ok, %{size: size}} when size <= 4096 <- File.stat(path),
         {:ok, bytes} <- File.read(path),
         {:ok, params} <- Jason.decode(bytes),
         {:ok, session} <- Session.configure(Session.new(card), params) do
      session
    else
      _ -> Mix.raise("Invalid bounded inputs file")
    end
  end

  defp session(card, [name]) do
    scenario = Enum.find(card["scenarios"], &(&1["id"] == name)) || Mix.raise("Unknown scenario")
    Session.select(card, scenario)
  end

  defp session(_, _),
    do: Mix.raise("Usage: mix tax.run ID [SCENARIO | --inputs FILE] [--output NEW_FILE]")
end
