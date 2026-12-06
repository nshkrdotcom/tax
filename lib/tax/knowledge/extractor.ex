defmodule Tax.Knowledge.Extractor do
  @moduledoc """
  Bounded, trusted-local Elixir syntax extraction without evaluation or macro
  expansion. Facts are scoped to literal module definitions, not a global
  bag of features. They identify syntax, not proven runtime ownership.
  """
  alias Tax.Knowledge.Matcher

  @max_bytes 262_144
  @scope_forms [:if, :unless, :case, :cond, :with, :for, :try, :receive, :fn, :->]

  @spec scan(binary()) :: {:ok, map()} | {:error, term()}
  def scan(source) when is_binary(source) and byte_size(source) <= @max_bytes do
    # Parsing may allocate atoms. Only use this interface on trusted local input.
    with {:ok, ast} <- Code.string_to_quoted(source, columns: true, token_metadata: true) do
      scope = %{
        module: nil,
        aliases: %{},
        aliases_uncertain: false,
        imports: %{},
        imports_uncertain: false,
        locals: MapSet.new()
      }

      state = %{modules: %{}, diagnostics: []}
      {_, state} = walk(ast, scope, state)

      modules =
        state.modules
        |> Map.values()
        |> Enum.sort_by(&{&1.start, &1.name})
        |> Enum.map(&finalize/1)

      {:ok, %{modules: modules, diagnostics: Enum.reverse(state.diagnostics)}}
    end
  end

  def scan(_), do: {:error, :source_too_large_or_invalid}

  @doc "Compatibility feature list; use scan/1 for module-local ranking."
  @spec features(binary()) :: {:ok, [String.t()]} | {:error, term()}
  def features(source) do
    with {:ok, result} <- scan(source) do
      {:ok, result.modules |> Enum.flat_map(& &1.features) |> Enum.uniq() |> Enum.sort()}
    end
  end

  defp finalize(module) do
    facts = module.facts |> Enum.uniq() |> Enum.sort_by(&{&1.start, &1.end, &1.feature})
    features = facts |> Enum.map(& &1.feature) |> Enum.uniq() |> Enum.sort()

    %{
      module
      | facts: facts,
        functions: Enum.sort_by(Map.values(module.functions), &{&1.start, &1.name})
    }
    |> Map.put(:features, features)
    |> Map.put(:candidates, Matcher.rank(features))
  end

  # Blocks are the only constructs in which declarations are threaded forward.
  # A function, branch or nested module receives a lexical copy, never mutates
  # its parent's aliases/imports. Quoted syntax and macros are not expanded.
  defp walk({:__block__, _, expressions}, scope, state), do: block(expressions, scope, state)

  defp walk({:defmodule, _, [name, [do: body]]} = ast, scope, state) do
    case declared_module(name, scope) do
      nil ->
        {scope, diagnostic(state, ast, "Dynamic module name unresolved")}

      name ->
        {first, last} = range(ast)
        key = {name, first}
        module = %{name: name, start: first, end: last, facts: [], functions: %{}}
        nested = %{scope | module: key, locals: local_functions(body)}
        state = put_in(state.modules[key], module)
        state = add(state, nested, "module:" <> name, {first, first})
        {_, state} = walk(body, nested, state)
        {nested_module_alias(scope, name), state}
    end
  end

  defp walk({:alias, _, [target | options]} = ast, scope, state) do
    case aliases(target, options, scope) do
      {:ok, pairs} ->
        Enum.reduce(pairs, {scope, state}, fn {short, full}, {env, acc} ->
          acc = add(acc, env, "alias:#{short}=#{full}", range(ast))
          {%{env | aliases: Map.put(env.aliases, short, full)}, acc}
        end)

      :unresolved ->
        {%{scope | aliases_uncertain: true},
         diagnostic(state, ast, "Alias target or options unresolved")}
    end
  end

  defp walk({:import, _, [target | options]} = ast, scope, state) do
    with name when is_binary(name) <- module_name(target, scope),
         {:ok, filter} <- import_filter(options) do
      state = add(state, scope, "import:" <> name, range(ast))
      {%{scope | imports: Map.put(scope.imports, name, filter)}, state}
    else
      _ ->
        {%{scope | imports_uncertain: true},
         diagnostic(state, ast, "Import target or filter unresolved")}
    end
  end

  defp walk({:use, _, [target | _]} = ast, scope, state) do
    state = module_fact(state, scope, "use:", target, ast)

    {scope,
     diagnostic(state, ast, "use invokes a macro; generated calls and definitions unresolved")}
  end

  defp walk({:@, _, [{:behaviour, _, [target]}]} = ast, scope, state),
    do: {scope, module_fact(state, scope, "behaviour:", target, ast)}

  defp walk({kind, _, [head | body]} = ast, scope, state) when kind in [:def, :defp] do
    state = function_fact(state, scope, kind, head, ast)
    {_, state} = walk(body, scope, state)
    {scope, state}
  end

  defp walk({kind, _, _} = ast, scope, state)
       when kind in [:quote, :unquote, :unquote_splicing, :defmacro, :defmacrop, :defdelegate] do
    {scope,
     diagnostic(state, ast, "#{kind} syntax is not expanded; generated behavior unresolved")}
  end

  defp walk({:=, _, [{:children, _, _}, children]} = ast, scope, state) when is_list(children) do
    state =
      Enum.reduce(children, state, fn child, acc ->
        target =
          case child do
            {mod, _} -> mod
            mod -> mod
          end

        if name = alias_name(target, scope),
          do: add(acc, scope, "child_spec_candidate:" <> name, range(child)),
          else: acc
      end)

    state = diagnostic(state, ast, "Literal children list; effective supervision unresolved")
    descend(children, scope, state)
  end

  defp walk({:apply, _, args} = ast, scope, state) when is_list(args) do
    state = diagnostic(state, ast, "Dynamic apply target unresolved")
    descend(args, scope, state)
  end

  defp walk({{:., _, [target, function]}, _, args} = ast, scope, state)
       when is_atom(function) and is_list(args) do
    state =
      cond do
        function == :apply ->
          diagnostic(state, ast, "Dynamic apply target unresolved")

        name = module_name(target, scope) ->
          add(state, scope, "call:#{name}.#{function}/#{length(args)}", range(ast))

        true ->
          diagnostic(state, ast, "Dynamic remote call target unresolved")
      end

    descend(args, scope, state)
  end

  defp walk({{:., _, [_]}, _, args} = ast, scope, state) when is_list(args) do
    state = diagnostic(state, ast, "Anonymous function invocation target unresolved")
    descend(args, scope, state)
  end

  defp walk({kind, _, args} = ast, scope, state) when kind in @scope_forms and is_list(args) do
    state = diagnostic(state, ast, "#{kind} scope: branch execution and macro effects unresolved")
    descend(args, scope, state)
  end

  defp walk({name, _, args} = ast, scope, state) when is_atom(name) and is_list(args) do
    state = imported_call(state, scope, name, length(args), ast)
    descend(args, scope, state)
  end

  # Literal 2-tuples are represented directly in quoted syntax (including
  # keyword entries); larger tuples use the :{} form. Do not infer a child.
  defp walk({first, second} = ast, scope, state) do
    state =
      if name = alias_name(first, scope),
        do: add(state, scope, "tuple_reference:" <> name, range(ast)),
        else: state

    descend([first, second], scope, state)
  end

  defp walk(list, scope, state) when is_list(list), do: descend(list, scope, state)
  defp walk(_, scope, state), do: {scope, state}

  defp block(expressions, scope, state) do
    Enum.reduce(expressions, {scope, state}, fn expression, {env, acc} ->
      walk(expression, env, acc)
    end)
  end

  # Arguments/branches are distinct lexical scopes. Only __block__ threads
  # declarations to subsequent expressions within that same block.
  defp descend(expressions, scope, state) do
    state =
      Enum.reduce(expressions, state, fn expression, acc ->
        elem(walk(expression, scope, acc), 1)
      end)

    {scope, state}
  end

  defp nested_module_alias(%{module: {parent, _}} = scope, name) do
    prefix = parent <> "."

    if String.starts_with?(name, prefix) do
      short = String.replace_prefix(name, prefix, "")

      if String.contains?(short, "."),
        do: scope,
        else: %{scope | aliases: Map.put(scope.aliases, short, name)}
    else
      scope
    end
  end

  defp nested_module_alias(scope, _), do: scope

  defp declared_module({:__aliases__, _, [:"Elixir" | _]} = ast, scope),
    do: module_name(ast, scope)

  defp declared_module({:__aliases__, _, [first | _]} = ast, scope) do
    name = module_name(ast, scope)

    cond do
      is_nil(name) -> nil
      is_nil(scope.module) -> name
      Map.has_key?(scope.aliases, Atom.to_string(first)) -> name
      true -> elem(scope.module, 0) <> "." <> name
    end
  end

  defp declared_module(atom, _scope) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp declared_module(_, _), do: nil

  defp module_name({:__aliases__, _, [:"Elixir" | parts]}, _scope), do: literal_parts(parts)

  defp module_name({:__aliases__, _, _}, %{aliases_uncertain: true}), do: nil

  defp module_name({:__aliases__, _, [first | rest]}, scope) when is_atom(first) do
    with suffix when is_binary(suffix) <- literal_parts([first | rest]) do
      short = Atom.to_string(first)

      case Map.fetch(scope.aliases, short) do
        {:ok, full} -> Enum.join([full | Enum.map(rest, &Atom.to_string/1)], ".")
        :error -> suffix
      end
    end
  end

  defp module_name({:__MODULE__, _, _}, %{module: {name, _}}), do: name

  defp module_name(atom, _) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp module_name(_, _), do: nil

  defp alias_name({:__aliases__, _, _} = ast, scope), do: module_name(ast, scope)
  defp alias_name(_, _), do: nil

  defp literal_parts(parts) do
    if parts != [] and Enum.all?(parts, &is_atom/1),
      do: Enum.map_join(parts, ".", &Atom.to_string/1)
  end

  defp aliases({{:., _, [prefix, :{}]}, _, members}, [], scope) do
    with full when is_binary(full) <- module_name(prefix, scope),
         true <-
           Enum.all?(members, fn
             {:__aliases__, _, parts} -> is_binary(literal_parts(parts))
             _ -> false
           end) do
      pairs =
        Enum.map(members, fn {:__aliases__, _, parts} ->
          {Atom.to_string(List.last(parts)), full <> "." <> literal_parts(parts)}
        end)

      {:ok, pairs}
    else
      _ -> :unresolved
    end
  end

  defp aliases(target, options, scope) do
    with name when is_binary(name) <- module_name(target, scope),
         short when is_binary(short) <- alias_short(name, options) do
      {:ok, [{short, name}]}
    else
      _ -> :unresolved
    end
  end

  defp alias_short(name, []), do: name |> String.split(".") |> List.last()

  defp alias_short(_, [[as: {:__aliases__, _, [short]}]]) when is_atom(short),
    do: Atom.to_string(short)

  defp alias_short(_, _), do: nil

  defp import_filter([]), do: {:ok, :all}

  defp import_filter([[{kind, entries}]]) when kind in [:only, :except] and is_list(entries) do
    if Enum.all?(entries, fn
         {name, arity} when is_atom(name) and is_integer(arity) and arity >= 0 -> true
         _ -> false
       end),
       do: {:ok, {kind, MapSet.new(entries)}},
       else: :unresolved
  end

  defp import_filter(_), do: :unresolved

  defp imported_call(state, scope, name, arity, ast) do
    signature = {name, arity}

    possible =
      scope.imports
      |> Enum.filter(fn {_, filter} -> permits?(filter, signature) end)
      |> Enum.sort()

    # An unrestricted import can compete even when the other module's exports
    # are unknown. Only infer a broad imported call for a known rule signature.
    known =
      Enum.filter(possible, fn {mod, filter} ->
        match?({:only, _}, filter) or Matcher.call_signature?(mod, name, arity)
      end)

    case {known, possible, MapSet.member?(scope.locals, signature) or scope.imports_uncertain} do
      {[{mod, _}], [_], false} -> add(state, scope, "call:#{mod}.#{name}/#{arity}", range(ast))
      {[], _, _} -> state
      _ -> diagnostic(state, ast, "Ambiguous imported/local call #{name}/#{arity}")
    end
  end

  defp permits?(:all, _), do: true
  defp permits?({:only, entries}, signature), do: MapSet.member?(entries, signature)
  defp permits?({:except, entries}, signature), do: not MapSet.member?(entries, signature)

  defp local_functions({:__block__, _, expressions}),
    do: Enum.reduce(expressions, MapSet.new(), &local_function/2)

  defp local_functions(expression), do: local_function(expression, MapSet.new())

  defp local_function({kind, _, [head | _]}, acc)
       when kind in [:def, :defp, :defmacro, :defmacrop] do
    case signature(head) do
      nil ->
        acc

      {name, arity} ->
        minimum = arity - defaults(head)
        Enum.reduce(minimum..arity, acc, &MapSet.put(&2, {name, &1}))
    end
  end

  defp local_function(_, acc), do: acc

  defp defaults({:when, _, [head | _]}), do: defaults(head)
  defp defaults({_, _, args}) when is_list(args), do: Enum.count(args, &match?({:\\, _, _}, &1))
  defp defaults(_), do: 0

  defp signature({:when, _, [head | _]}), do: signature(head)
  defp signature({name, _, args}) when is_atom(name) and is_list(args), do: {name, length(args)}
  defp signature({name, _, nil}) when is_atom(name), do: {name, 0}
  defp signature(_), do: nil

  defp function_fact(state, %{module: nil}, _, _, ast),
    do: diagnostic(state, ast, "Definition outside a literal module unresolved")

  defp function_fact(state, scope, kind, head, ast) do
    case signature(head) do
      nil ->
        diagnostic(state, ast, "Dynamic function head unresolved")

      {name, arity} ->
        {first, last} = range(head)
        full = "#{elem(scope.module, 0)}.#{name}/#{arity}"
        function = %{name: full, start: first, end: last}
        state = update_in(state.modules[scope.module].functions, &Map.put_new(&1, full, function))

        if kind == :def,
          do: add(state, scope, "callback:#{name}/#{arity}", {first, last}),
          else: state
    end
  end

  defp module_fact(state, scope, prefix, target, ast) do
    if name = module_name(target, scope),
      do: add(state, scope, prefix <> name, range(ast)),
      else: diagnostic(state, ast, "#{prefix} target unresolved")
  end

  defp add(state, %{module: nil}, _, _), do: state

  defp add(state, scope, feature, {first, last}) do
    fact = %{feature: feature, start: first, end: last}
    update_in(state.modules[scope.module].facts, &[fact | &1])
  end

  defp diagnostic(state, ast, message) do
    {first, last} = range(ast)
    update_in(state.diagnostics, &[%{start: first, end: last, message: message} | &1])
  end

  # Inclusive source lines covered by parser token metadata (not guessed
  # character offsets or reconstructed text). The index slices original bytes.
  defp range(ast) do
    {_, lines} =
      Macro.prewalk(ast, [], fn
        {_, meta, _} = node, acc when is_list(meta) -> {node, metadata_lines(meta) ++ acc}
        node, acc -> {node, acc}
      end)

    case lines do
      [] -> {1, 1}
      _ -> Enum.min_max(lines)
    end
  end

  defp metadata_lines(meta) do
    [
      Keyword.get(meta, :line)
      | Enum.map([:closing, :end, :do], fn key ->
          case Keyword.get(meta, key) do
            value when is_list(value) -> Keyword.get(value, :line)
            _ -> nil
          end
        end)
    ]
    |> Enum.filter(&is_integer/1)
  end
end
