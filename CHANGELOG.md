# Changelog

## Unreleased

## 0.10.0 - 2026-12-29

### Added

- Pass a SpecificationTrace invocation to [`choice(..., tracing:)`](Documentation/DecisionTracing.md#carry-a-choice-across-suspension) to carry both the resolution (`origin`) and policy completion (`governingRule`) with the typed result. Each acceptance, fallback or abstention links to the completed acceptance policy evaluation that governed it.

### Changed

- Require [SpecificationCore 2.3.0](https://github.com/SoundBlaster/SpecificationCore/releases/tag/2.3.0) or later in the 2.x series with the `Tracing` trait. SwiftDecision and Core share [SpecificationTrace 0.1.0](https://github.com/SoundBlaster/SpecificationTrace/releases/tag/0.1.0).

## 0.9.0 - 2026-10-27

### Added

- Add the experimental `SwiftDecisionGLiNER` product and `GLiNER` trait for a separately provisioned GLiNER2.5-small Core ML checkpoint, with INT8 export tooling, ordered Noul/Choice/Score outputs and opt-in local parity checks.
- Add optional canonical Choice ordering to reduce sensitivity to option order; the default preserves caller order.
- Publish a separately downloaded Core ML model distribution with provenance, license notices, and checksums; model weights remain outside SwiftPM.

## 0.8.0 - 2026-10-11

### Added

- Add injectable `DecisionClock` time and cancellable waiting for inference budgets and timeouts, with a system-uptime default that preserves deployment targets.
- Add provider-neutral `APIEndpoint` configuration for provider defaults, API roots, and complete operation URLs.
- Let the OpenAI Decisions adapter append `/decisions` to API roots or use a complete operation URL unchanged. Custom endpoints require an explicit API key.

### Fixed

- Use absolute deadlines when starting timeout tasks, and replace short real-time sleeps in budget tests with manually advanced time.

## 0.7.0 - 2026-10-09

### Added

- Add the optional `SwiftDecisionOpenAI` product for OpenAI's Decisions API, mapping Noul, Choice, and Score to native `predicate`, `choice`, and `score` questions.
- Support explicit HTTPS API roots for compatible gateways without adding an OpenAI SDK dependency to the core product.

### Fixed

- Preserve the leading slash when constructing the `/decisions` endpoint so the official API root and nested gateway roots resolve correctly.

## 0.6.0 - 2026-10-02

### Added

- Add invocation-scoped `DecisionBudget` values that can bound multiple Noul, Choice, and Score calls.
- Add provider-independent `DecisionFailureCategory` classification.

## 0.5.0 - 2026-09-24

### Added

- Add an invocation-scoped `orderedTrace` that merges SwiftDecision lifecycle checkpoints with SpecificationCore spans on one monotonic timeline.
- Add `decisionTraceHandler` snapshots for successful, abstaining, fallback, failed, and cancelled decisions.

### Changed

- Preserve the existing `trace`, `specificationTrace`, and `specificationTraceHandler` APIs alongside the merged timeline.

## 0.4.0

### Changed

- Raise the minimum iOS deployment target from iOS 13 to iOS 15. Apps that still support iOS 13 or 14 should remain on SwiftDecision 0.3.x using `.upToNextMinor(from: "0.3.0")` so SwiftPM cannot select 0.4.0.

### Added

- Add an iOS 15 Simulator build to the Swift 6.4 CI job.

## 0.3.0

### Added

- Expose `SpecificationCore` evaluation events on `DecisionResult.specificationTrace` for request validation, policy routing, backend evaluation, output validation, and acceptance thresholds.
- Add `SpecificationTraceHandler` to receive specification events for successful and failed decisions.
- Integrate `SpecificationCore` 2.0.0 with its `Tracing` trait enabled.

### Changed

- `DecisionTraceMode.enabled` collects both decision lifecycle and specification events. `.disabled` suppresses both trace streams and the specification trace callback.

### Validation

- CI passed on Swift 6.3.3 and Swift 6.4 with default traits, and on Swift 6.4 with the native `MLX` trait.
- A consumer package using `result.specificationTrace` compiled successfully.
