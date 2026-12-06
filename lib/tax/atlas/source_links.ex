defmodule Tax.Atlas.SourceLinks do
  @moduledoc "Local Git provenance. Never probes a remote or accepts a browser-supplied path."
  alias Tax.Atlas.Descriptor

  def normalize(remote) when is_binary(remote) do
    case Regex.run(
           ~r/\A(?:https:\/\/github\.com\/|ssh:\/\/(?:git@)?github\.com(?::22)?\/|(?:git@)?github\.com:|git:\/\/github\.com\/)([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+?)(?:\.git)?\/?\z/i,
           String.trim(remote)
         ) do
      [_, owner, repo] when owner not in [".", ".."] and repo not in [".", ".."] ->
        "https://github.com/" <> owner <> "/" <> repo

      _ ->
        nil
    end
  end

  def normalize(_), do: nil

  def metadata do
    root = Application.get_env(:tax, :source_root, File.cwd!())

    with {:ok, top} <- git(root, ["rev-parse", "--show-toplevel"]),
         true <- Path.expand(top) == Path.expand(root),
         {:ok, head} <- git(root, ["rev-parse", "HEAD"]),
         true <- Regex.match?(~r/\A[0-9a-f]{40,64}\z/, head),
         {:ok, tree} <- git(root, ["ls-tree", "-r", "HEAD"]),
         {:ok, changes} <- git(root, ["status", "--porcelain", "--untracked-files=normal"]) do
      remote =
        case git(root, ["config", "--get", "remote.origin.url"]) do
          {:ok, url} -> normalize(url)
          _ -> nil
        end

      blobs = blobs(tree)

      files =
        Descriptor.document()["sources"]
        |> Enum.uniq_by(& &1["path"])
        |> Map.new(fn s ->
          path = s["path"]
          state = verify(root, path, s["sha256"], blobs[path], head)
          {path, state}
        end)

      %{
        repository: remote,
        revision: head,
        dirty: changes != "",
        publication: "not_checked",
        files: files
      }
    else
      _ -> %{repository: nil, revision: nil, dirty: nil, publication: "unavailable", files: %{}}
    end
  end

  defp blobs(tree) do
    tree
    |> String.split("\n", trim: true)
    |> Enum.reduce(%{}, fn line, acc ->
      case Regex.run(~r/\A100(?:644|755) blob ([0-9a-f]+)\t(.+)\z/, line) do
        [_, hash, path] -> Map.put(acc, path, hash)
        _ -> acc
      end
    end)
  end

  defp verify(root, path, expected, blob, head) do
    file = Path.join(root, path)

    with {:ok, %{type: :regular}} <- File.lstat(file), {:ok, bytes} <- File.read(file) do
      sha = :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
      algo = if byte_size(head) == 64, do: :sha256, else: :sha

      hash =
        :crypto.hash(algo, ["blob ", Integer.to_string(byte_size(bytes)), <<0>>, bytes])
        |> Base.encode16(case: :lower)

      cond do
        sha != expected -> "stale_anchor"
        hash != blob -> "local_only"
        true -> "committed"
      end
    else
      _ -> "unavailable"
    end
  end

  def location(source, meta) do
    status = Map.get(meta.files, source["path"], "unavailable")

    url =
      if status == "committed" and meta.repository do
        path =
          source["path"]
          |> String.split("/")
          |> Enum.map_join("/", &URI.encode(&1, fn c -> URI.char_unreserved?(c) end))

        meta.repository <>
          "/blob/" <> meta.revision <> "/" <> path <> "#L#{source["start"]}-L#{source["end"]}"
      end

    %{status: status, url: url}
  end

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  rescue
    _ -> :error
  end
end
