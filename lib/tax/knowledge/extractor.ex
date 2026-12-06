defmodule Tax.Knowledge.Extractor do
  @moduledoc "A local developer-only syntax extractor. No macro expansion or evaluation."
  @max_bytes 262_144

  @spec features(binary()) :: {:ok, [String.t()]} | {:error, term()}
  def features(source) when is_binary(source) and byte_size(source) <= @max_bytes do
    # Only use on trusted local source. Elixir parsing may allocate atoms.
    with {:ok, ast} <- Code.string_to_quoted(source, columns: true) do
      {_, result} =
        Macro.prewalk(ast, MapSet.new(), fn node, acc ->
          {node, Enum.reduce(feature(node), acc, &MapSet.put(&2, &1))}
        end)

      {:ok, result |> MapSet.to_list() |> Enum.sort()}
    end
  end

  def features(_), do: {:error, :source_too_large_or_invalid}

  defp feature({:use, _, [mod | _]}), do: module_feature("use:", mod)
  defp feature({:@, _, [{:behaviour, _, [mod]}]}), do: module_feature("behaviour:", mod)
  defp feature({:def, _, [head | _]}), do: callback_feature(head)

  defp feature({{:., _, [mod, function]}, _, args}) when is_atom(function) and is_list(args) do
    case module_name(mod) do
      nil -> []
      name -> ["call:#{name}.#{function}/#{length(args)}"]
    end
  end

  defp feature(_), do: []
  defp callback_feature({:when, _, [head | _]}), do: callback_feature(head)

  defp callback_feature({name, _, args}) when is_atom(name) and is_list(args),
    do: ["callback:#{name}/#{length(args)}"]

  defp callback_feature(_), do: []

  defp module_feature(prefix, mod) do
    case module_name(mod) do
      nil -> []
      name -> [prefix <> name]
    end
  end

  defp module_name({:__aliases__, _, parts}) do
    if Enum.all?(parts, &is_atom/1), do: Enum.map_join(parts, ".", &Atom.to_string/1), else: nil
  end

  defp module_name(atom) when is_atom(atom), do: Atom.to_string(atom)
  defp module_name(_), do: nil
end
