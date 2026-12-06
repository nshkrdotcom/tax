# Laws, derivations and assurance

## Preserve the formal vocabulary

Tax inherits the law/assumption/obligation distinction from the supplied Foundry design material. A law states a property; assumptions specify the world in which it is meaningful; a mechanism supplies machinery intended to satisfy the law; evidence supports or contradicts a scoped claim. A law panel must show **what is guaranteed, what assumptions make it possible, why it follows, and how that claim was checked**.

Do not say that a graph or a passing scenario proves a theorem. A `satisfied_by` edge is a design claim until verified. A proof sketch is distinct from a checked proof; a finite state predicate is distinct from a temporal or liveness property. Tax v1 only implements executable state predicates for its pure models and curated runtime expectations for other cards.

## Example: bounded admission

Let `H` be a set/list of held stable operation keys and `C` a fixed positive capacity. Define the safety law:

```text
CAP-1:  ∀ reachable states s, |H(s)| ≤ C
CAP-2:  ∀ key k, count(H(s), k) ≤ 1
```

Premises: the initial value is empty; all local mutations are applied through the reducer; acquire of an existing key leaves the state unchanged; acquire of a fresh key inserts only if `|H| < C`; release removes a key, never adds. Induction sketch: the base case trivially holds; each enabled transition preserves both properties. Rejected actions and repeated releases do not increase cardinality. A later proof checker can consume the transition relation. The executable predicate `Admission.laws/1` evaluates a state, not the universal quantification. The property test and explorer are evidence within their bounds.

The GenServer owner serializes local commands. The same proof sketch can apply to its sequence of pure transitions if implementation conformance and exclusive state ownership are established. A snapshot shows current state only, not all history. Across nodes, local capacity `C` on each owner does not establish a global capacity of `C`.

## Example: split vote safety

For fixed membership of size three, a majority has size two. Any two majority sets intersect. If each voter gives at most one vote in a term, two distinct candidates cannot each receive a majority in that term. The abstract Raft model records term-scoped leaders and checks `RAFT-1`. It excludes log freshness, stable storage, network messages, timing, membership changes and real elections; its global term abstraction is not full Raft. The visualization can show split/denied and election transitions without claiming the implementation of the real protocol.

## Example: 2PC uncertainty and fenced sink

A prepared participant cannot infer commit or abort from a timeout. Two admissible worlds may produce the same local observation. A coordinator decision can be known in the model while the participant does not know it. `2PC-1` checks that a terminal participant matches the abstract decision. It is not an argument for nonblocking progress. The delivery lifecycle similarly denies retry after an ambiguous timeout until fixture evidence is supplied; `DEL-1` says done implies evidence, `DEL-2` says at most one dispatch in this one-shot abstraction.

For fencing, the epoch check, stable key lookup, payload compatibility and effect insert occur in a single pure transition. `FEN-1` checks effect count versus distinct keys. A real transactional sink would require appropriate isolation, atomic guard/mutation enforcement and stable identities. The spike has no actual persistence layer. A registry entry, lease timeout or previous owner's local belief is not an authority token enforced at a sink.

## Assurance ladder

| Level | Evidence | Scope |
|---|---|---|
| 0 | Curated declaration and proof sketch | reviewed semantics; not checked |
| 1 | State predicate at selected frame | exact modeled state only |
| 2 | Property tests and bounded exploration | chosen generators/actions, depth, state cap |
| 3 | Formal model checker | exact model, fairness, finite bounds or proof obligations |
| 4 | Independent implementation conformance | harness-controlled schedule, trusted probes, exact implementation revision |
| 5 | Inductive machine-checked proof / refinement | explicit theorem and assumptions; never unqualified production certification |

`Tax.Core.Explorer.check/3` is deterministic BFS over the union of curated executable scenario commands. It uses immutable state values as visited keys, shortest paths to each state, depth at most six and state cap at most 2,000; the UI uses depth four, 512 states. It returns `bounded_pass`, `counterexample`, `inconclusive` or `not_applicable`. The first cap hit returns inconclusive; it does not hide unexplored states. Counterexamples include the failed law IDs, command path and state. Counts are discovered states and successful transition evaluations, not total real schedules. This works for state predicates only; path-dependent properties require state augmentation or a different backend. Invalid commands are not enabled. Repeated/no-op state transitions are deduplicated. A finite curated action alphabet is deliberately not every possible environment action. CLI `mix tax.check ID DEPTH` uses a larger state cap, exits nonzero for a counterexample, and reports inconclusive explicitly in the JSON.

## How to extend assurance without rebuilding the UI

Define an adapter port accepting a versioned executable transition system, declared world, law bindings, initial states, fairness and model bounds; return normalized runs, traces and scoped evidence. Test ExTLA integration against composed atomic actions and counterexample export first, as the supplied Foundry follow-up recommends. Keep a pure model representation independent of the backend. An implementation adapter should execute the relevant causal schedule on controlled fixtures; an independent acceptance harness owns assertions, fault controllers and probes. Application-authored telemetry cannot grade itself.

Required future mutation checks include removing capacity guard, changing duplicate identity, admitting a stale fencing epoch, splitting atomic guard from effect, retrying an ambiguous irreversible effect, violating one-vote-per-term and ignoring highest accepted Paxos value. The included tests cover selected pure and local runtime expectations, not this entire mutation suite. Do not unlock the laws to make implementation tests pass. Pin law versions, model versions, implementation revision, bounds, seed/schedule and observation gaps to every result before carrying evidence into future codebase revisions.
