# Decision tracing

SwiftDecision combines application-level decision checkpoints with SpecificationCore rule evaluations. A decision invocation owns one `SpecificationTraceTimeline`, so both event sources can be read in their actual order without comparing wall-clock timestamps.

## Read a returned decision

`DecisionResult.trace` and `DecisionResult.specificationTrace` remain available for consumers that use the event streams separately. Use `orderedTrace` to interleave them:

```swift
let result = try await engine.choice(
    instructions: "Choose a team.",
    context: "The customer was charged twice.",
    options: options
)

for record in result.orderedTrace.records {
    switch record {
    case let .lifecycle(event):
        print(event.position.sequence, "checkpoint", event.stage)
    case let .specification(event):
        print(
            event.startPosition?.sequence as Any,
            "span",
            event.name,
            event.outcome,
            event.completionPosition?.sequence as Any
        )
    }
}
```

Records are ordered by their start or point position. A SpecificationCore event is a span: use its completion position and outcome when displaying how long a rule ran and how it finished. A lifecycle event is a checkpoint, not a Boolean validation result. Positions order records on one timeline. Calls with their own local recorders start independent timelines. Invocations in the same shared session use one clock and retain distinct identities.

## Carry a choice across suspension

SwiftDecision 0.10.0 enables the `Tracing` trait of SpecificationCore 2.3.0 and shares SpecificationTrace 0.1.0 with Core. To create invocations in your app, declare the package directly and add its product to the calling target.

```swift
// Package dependencies
.package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0")

// Target dependencies
.product(name: "SpecificationTrace", package: "SpecificationTrace")
```

Allocate one invocation for each call, including retries with identical inputs. Keep the expected invocation separately from the result carried to the consumer.

```swift
import SpecificationTrace
import SwiftDecision

let session = TraceSession(capacity: 256)
let producer = session.invocation()
let result = try await engine.choice(
    instructions: "Choose a team.", context: message, options: options,
    tracing: producer
)
await Task.yield()
if let team = result.value {
    apply(team)
    result.origin.fold(
        recorded: { reference in inspect(reference.identity, expected: producer) },
        lost: { reason in reportLoss(reason) }
    )
}
```

The engine retains the completion returned with the acceptance policy's Boolean in `result.governingRule`. Check the resolution's `after` link against this independently carried reference. A second invocation of the same rule at the same site can produce the same Boolean and a distinct completion.

```swift
if case let .recorded(rule) = result.governingRule,
   case let .recorded(resolution) = result.origin {
    let records = producer.snapshot().records
    let point = records.first { $0.identity == resolution.identity }
    let evaluation = records.first { $0.identity == rule.identity }
    let linked = point?.after == rule.identity && evaluation?.kind == .completed
    inspectLink(linked)
}
```

The policy completion can survive a lost resolution when the session reaches capacity between these writes. In the invocation snapshot, check the rule's completed status, `SpecificationRuleStage`, and `DecisionResolutionStage.acceptancePolicySite`. Read the point's category as `DecisionResolution`. Both an accepted prediction and a fallback can yield the same label. Each gets a separate reference. An abstention also records a resolution and has no value to deliver.

The shared records contain stage identities, positions, links and numeric categories. Keep prompt data, model identifiers, labels, rule names and reason strings in their original context. A lost origin leaves the typed outcome usable. When you omit `tracing:` or supply an invocation from `TraceSession.disabled()`, the shared origin reports `.lost(.disabled)`. With the default engine configuration, local lifecycle events, specification events and callbacks still run. Set the engine's `traceMode` to `.disabled` to suppress both local recording and shared writes. The caller can inspect the reached prefix after a throw and close the session after all consumers finish.

## Inspect thrown calls

A thrown decision has no `DecisionResult`. Supply `decisionTraceHandler` to receive the accumulated timeline before the original error is rethrown:

```swift
let engine = DecisionEngine(
    backend: backend,
    decisionTraceHandler: { snapshot in
        for record in snapshot.records {
            // Persist or render content-free trace metadata.
        }
    }
)
```

The callback runs once for each traced invocation, including success, fallback, abstention, request validation errors, backend failures, timeouts, and cancellation. An early error may have an empty snapshot. Calls on the same engine may invoke the callback concurrently, so the handler should be thread-safe and return promptly. Errors remain thrown errors; the trace does not replace the result or error as the source of outcome.

`specificationTraceHandler` remains available for consumers that need only SpecificationCore events. `traceMode: .disabled` suppresses both trace handlers and collections while leaving decision results, thrown errors, and metrics unchanged.

## Privacy and model identifiers

Trace events contain stage names, stable specification names, outcomes, positions, durations, and model identifiers. They do not contain prompts, option text, predictions, credentials, or request identifiers. Treat model identifiers and trace data according to the application's own logging policy.
