# Knowledge and discovery

## The knowledge base is not the runtime

The curated machinery definitions describe mechanisms, their assumptions, lawful behavior, failure modes and realization references. They are not a claim that every matching code fragment implements the mechanism correctly. In the supplied Foundry framing, distinguish mechanism knowledge, engineering methods, realizations and reviewed cases. Tax's first catalog is a deliberately small subset: templates plus curated realization metadata in one file. A candidate matcher is a separate subsystem.

## Traditional extraction before learned ranking

```mermaid
flowchart LR
  S[Trusted source snapshot] --> I[Static index: syntax, symbols, source anchors]
  I --> F[Feature facts with provenance]
  F --> R[Rules / graph pattern matching]
  K[Versioned mechanism library] --> R
  R --> C[Candidate instances + matched/missing facts]
  C --> H[Review / reject / refine]
  H --> P[Reviewed projections]
  P --> E[Optional runtime corroboration]
  E --> K2[Reviewed learning proposals]
  K2 -. human acceptance .-> K
```

V1 includes `Tax.Knowledge.Extractor.features/1` and `Matcher.rank/1`. The extractor parses trusted local source through `Code.string_to_quoted` and `Macro.prewalk` without expanding macros or evaluating code. It extracts literal `use`, `@behaviour`, function-head and remote-call features. The matcher uses explicit feature sets, ranks by the fraction matched, and returns matched and missing facts with `status: candidate`. Score is feature coverage, not probability of correctness. It does not resolve aliases, imports, macros, dynamic dispatch, generated modules or semantic purity. Parsing may allocate atoms; **do not expose this extractor to untrusted browser input or remote source**. The CLI accepts an operator-chosen trusted local path and has a 256 KiB parser cap. Future untrusted indexing belongs in a short-lived isolated worker with resource limits.

The current UI navigates curated cards; it does not perform automatic source identification. `mix tax.match lib/tax/runtime/ledger.ex` demonstrates the start of a traditional discovery pipeline. No model API is required. A candidate with missing features stays a candidate. Source anchor hashes and exact snippets are stronger grounding than a model's plausible prose.

## Expansion: an engineering graph, not a vector store

Index build-time facts first:

| Fact family | Example | Extraction strategy |
|---|---|---|
| Module/symbol | `Tax.Runtime.Ledger` callback `c:GenServer.handle_call/3` | AST + file/range, then compiler metadata |
| Declared behavior | `use GenServer`, `@behaviour :gen_statem` | syntactic AST and behavior declarations |
| Child spec | restart type, strategy, child start function | static options plus runtime `which_children` sampling |
| Communication | call/cast/send/receive, monitor/link | call-site facts and typed endpoints; unknown dynamic targets |
| State ownership | callback state input/return, ETS owner, transaction | callback and dataflow patterns; explicit ambiguity |
| Effect boundary | external call, persistence, task spawn | reviewed effect classifications and call graph |
| Protocol feature | epoch compare, vote count, quorum intersection | structural pattern + domain binding + test/law evidence |
| Realization evidence | observed event with source revision | instrumented adapter and independent probe |

Use Datalog-style relational joins or simple indexed maps to match role patterns and relations. Begin with transparent positive and negative evidence rules. Example: `use:GenServer ∧ callback:handle_call/3` identifies a likely local state owner; it does not establish exclusive access, serialization across multiple processes, or absence of bypass mutations. A state machine candidate requires evidence of distinct states and guards/transition structure; a function named `vote` does not prove Raft. Separate lexical similarity from semantics.

### Candidate record (proposed v2)

```yaml
candidate_id: candidate-17
project_revision: exact-commit
mechanism_template: otp.gen_server@1
bindings:
  owner: Tax.Runtime.Ledger
  callbacks: [handle_call/3]
positive_facts: [source-fact-12, source-fact-19]
missing_facts: [exclusive_mutation_boundary]
contradictions: []
score: 0.67
status: proposed
review: null
```

A reviewer can accept it, correct bindings, mark unknown or reject it. Retain alternatives; keep decisions auditable. Build the projection only from supported facts; a partial graph is preferable to invented machinery. Runtime observations may corroborate an identified process or path but not silently establish completeness.

## Beyond simple rules

Once a labeled corpus exists, evaluate ranking quality on held-out repositories, then optionally introduce embedding retrieval for synonyms or an LLM for hypothesis generation. It may propose bindings, missing assumptions and explanations; deterministic validation must check IDs, references, types and source evidence. It must not invent source ranges, execute suggested commands, redefine laws or merge observations into global fact. Benchmark the traditional baseline before adding learned machinery. Use precision/recall on known mechanism instances, source-anchor exactness, false claim rates, review burden and time to locate the responsible mechanism. Favor uncertainty over plausible fabrication.

## Knowledge acquisition

Separate stable template IDs and versions from concrete instances. Review sources, applicable assumptions, examples and counterexamples. Add formal semantics where possible. Store in Git until queries and versioning genuinely require a database. A completed experiment may propose a new case; it cannot rewrite trusted knowledge automatically. The goal is compounding knowledge, not a brittle ontology with thousands of untested categories.
