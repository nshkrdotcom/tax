defmodule Tax.ExtractorTest do
  use ExUnit.Case, async: true
  alias Tax.Knowledge.Extractor

  test "literal modules, grouped aliases, explicit and broad imports stay in lexical scope" do
    source = """
    defmodule Example.First do
      alias Task.{Supervisor, Other}
      import Task, only: [yield: 2]
      def run(pool) do
        task = Supervisor.async_nolink(pool, fn -> 1 end)
        yield(task, 50)
      end
      def shadow(pool) do
        alias Other.Supervisor, as: Supervisor
        Supervisor.async_nolink(pool, fn -> 2 end)
      end
      def second(pool), do: Supervisor.async_nolink(pool, fn -> 3 end)
      defmodule Nested do
        import Registry
        def get(registry, key), do: lookup(registry, key)
      end
    end
    defmodule Example.Second do
      def run(pool), do: Supervisor.async_nolink(pool, fn -> 0 end)
    end
    """

    assert {:ok, %{modules: [first, nested, second]}} = Extractor.scan(source)
    assert first.name == "Example.First" and nested.name == "Example.First.Nested"
    assert second.name == "Example.Second"
    assert "call:Task.Supervisor.async_nolink/2" in first.features
    assert "call:Task.yield/2" in first.features
    assert "call:Task.Other.Supervisor.async_nolink/2" in first.features
    assert Enum.count(first.facts, &(&1.feature == "call:Task.Supervisor.async_nolink/2")) == 2
    assert "call:Registry.lookup/2" in nested.features
    refute "call:Registry.lookup/2" in first.features
    refute "call:Task.Supervisor.async_nolink/2" in second.features
    assert Enum.any?(first.candidates, &(&1.id == "task" and &1.score == 1.0))
    assert Enum.all?(second.candidates, &(&1.id != "task"))

    lines = String.split(source, "\n", trim: true)

    for module <- [first, nested, second], fact <- module.facts do
      assert 1 <= fact.start and fact.start <= fact.end and fact.end <= length(lines)
    end

    assert Enum.any?(first.facts, fn f ->
             f.feature == "call:Task.yield/2" and Enum.at(lines, f.start - 1) =~ "yield(task, 50)"
           end)
  end

  test "ambiguous imports and dynamic/quoted calls are unresolved rather than attributed" do
    source = """
    defmodule Example.Ambiguous do
      import Task, only: [yield: 2]
      import Unknown, only: [yield: 2]
      def dynamic(mod, pool) do
        mod.async_nolink(pool, fn -> 0 end)
        apply(mod, :yield, [pool, 50])
        yield(pool, 50)
        quote do
          Task.Supervisor.async_nolink(pool, fn -> 1 end)
        end
      end
      def text, do: "use GenServer; Task.yield(a,b)"
    end
    """

    assert {:ok, %{modules: [module], diagnostics: diagnostics}} = Extractor.scan(source)
    refute Enum.any?(module.features, &String.starts_with?(&1, "call:Task."))
    assert Enum.any?(diagnostics, &String.contains?(&1.message, "Ambiguous imported/local"))
    assert Enum.any?(diagnostics, &String.contains?(&1.message, "Dynamic remote"))
    assert Enum.any?(diagnostics, &String.contains?(&1.message, "Dynamic apply"))
    assert Enum.any?(diagnostics, &String.contains?(&1.message, "quote syntax"))
  end

  test "aliases declared in branch scopes do not leak and multiline facts use token ranges" do
    source = """
    defmodule Example.Branches do
      alias Registry, as: R
      def check(registry, key) do
        if key do
          alias Other, as: R
          R.lookup(registry, key)
        end
        R.lookup(
          registry,
          key
        )
      end
    end
    """

    assert {:ok, %{modules: [module]}} = Extractor.scan(source)
    assert "call:Other.lookup/2" in module.features

    assert [%{start: 8, end: 11}] =
             Enum.filter(module.facts, &(&1.feature == "call:Registry.lookup/2"))
  end

  test "parser errors and byte limits cannot become candidates" do
    assert {:error, _} = Extractor.scan("defmodule Broken do")
    assert {:error, :source_too_large_or_invalid} = Extractor.scan(String.duplicate("x", 262_145))
  end
end
