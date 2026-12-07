defmodule Tax.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source "https://github.com/nshkrdotcom/tax"
  @design ~w(docs/design/01_requirements.md docs/design/02_runtime_machines.md docs/design/03_discovery.md docs/design/04_backlog.md docs/design/05_references.md)
  @guides ~w(guides/01_start.md guides/02_experience.md guides/03_architecture.md guides/04_machinery_contract.md guides/05_evidence.md guides/06_laws.md guides/07_knowledge.md guides/08_implementation.md guides/09_operations.md guides/10_catalog.md guides/11_validation.md)

  def project do
    [
      app: :tax,
      version: @version,
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      aliases: aliases(),
      name: "Tax",
      description: "An evidence-aware machinery workbench for Elixir and OTP",
      source_url: @source,
      homepage_url: @source,
      package: package(),
      docs: docs(),
      dialyzer: [plt_add_apps: [:mix, :ex_unit], flags: [:error_handling, :underspecs]]
    ]
  end

  def cli, do: [preferred_envs: [check: :test]]

  def application, do: [mod: {Tax.Application, []}, extra_applications: [:logger, :crypto]]
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:phoenix, "~> 1.8.17"},
      {:phoenix_live_view, "~> 1.2.15"},
      {:phoenix_html, "~> 4.4.0"},
      {:phoenix_pubsub, "~> 2.4.1"},
      {:bandit, "~> 1.15.0"},
      {:plug, "~> 1.20.4"},
      {:jason, "~> 1.4.5"},
      {:telemetry, "~> 1.4.2"},
      {:esbuild, "~> 0.10.1", runtime: Mix.env() == :dev},
      {:ex_doc, "~> 0.40.4", only: :dev, runtime: false},
      {:credo, "~> 1.7.19", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4.8", only: [:dev, :test], runtime: false},
      {:stream_data, "~> 1.4.0", only: :test},
      {:lazy_html, "~> 0.1.14", only: :test}
    ]
  end

  defp aliases do
    [
      setup: ["deps.get", "assets.setup", "assets.build"],
      "assets.setup": ["esbuild.install --if-missing"],
      "assets.build": ["esbuild tax"],
      "assets.deploy": ["esbuild tax --minify", "phx.digest"],
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "test",
        "credo --strict",
        "dialyzer"
      ]
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source},
      files:
        ~w(lib config priv/catalog priv/static/assets/tax.svg priv/static/visualization-assets assets guides docs/design docs/atlas-spec docs/baseline-handoff.md scripts preview test experiments mix.exs mix.lock README.md HANDOFF.md CHANGELOG.md LICENSE MANIFEST.json .formatter.exs .gitignore)
    ]
  end

  defp docs do
    [
      main: "readme",
      logo: "assets/tax.svg",
      assets: %{"assets" => "assets"},
      source_ref: "main",
      extras:
        ["README.md", "HANDOFF.md", "CHANGELOG.md", {"LICENSE", title: "MIT License"}] ++
          @guides ++ @design ++ ["docs/baseline-handoff.md"],
      groups_for_extras: [
        "Getting started": ~w(README.md HANDOFF.md guides/01_start.md guides/02_experience.md),
        Architecture:
          ~w(guides/03_architecture.md guides/04_machinery_contract.md guides/05_evidence.md),
        "Engineering semantics":
          ~w(guides/06_laws.md guides/07_knowledge.md guides/10_catalog.md),
        Construction:
          ~w(guides/08_implementation.md guides/09_operations.md guides/11_validation.md),
        "Design specifications": @design,
        "Release notes": ["CHANGELOG.md"],
        License: ["LICENSE"]
      ],
      groups_for_modules: [
        Core: [~r/^Tax\.Core/],
        Runtime: [~r/^Tax\.Runtime/],
        Knowledge: [~r/^Tax\.Knowledge/],
        Web: [~r/^TaxWeb/]
      ]
    ]
  end
end
