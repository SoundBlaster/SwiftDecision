import SpecificationCore
import SpecificationTrace
import SwiftDecision
import Testing

struct DecisionOriginTests {
    private let options = [
        ChoiceOption(label: "deny", description: "private first"),
        ChoiceOption(label: "allow", description: "private second"),
    ]

    private func engine(_ first: Double, mode: DecisionTraceMode = .enabled) -> DecisionEngine {
        DecisionEngine(
            backend: ClosureDecisionBackend { _ in
                DecisionPrediction(probabilities: [first, 1 - first], modelIdentifier: "private provider")
            },
            configuration: .init(
                policies: .init(choice: .init(minimumProbability: 0.8, minimumConfidence: 0)),
                traceMode: mode
            )
        )
    }

    private func run(
        _ engine: DecisionEngine,
        in invocation: TraceInvocation,
        fallback: String? = "deny"
    ) async throws -> DecisionResult<String> {
        try await engine.choice(
            id: "repeated", instructions: "private prompt", context: "private context",
            options: options, fallback: fallback, tracing: invocation
        )
    }

    @Test(arguments: [DecisionResolution.accepted, .fallback, .abstained])
    func linksActualEvaluationThroughLabelMapping(_ resolution: DecisionResolution) async throws {
        let invocation = TraceSession().invocation()
        let result = try await run(
            engine(resolution == .accepted ? 0.9 : 0.49),
            in: invocation,
            fallback: resolution == .abstained ? nil : "deny"
        )
        await Task.yield()
        #expect(result.value == (resolution == .abstained ? nil : "deny"))
        switch (resolution, result.outcome) {
        case (.accepted, .accepted("deny")), (.fallback, .fallback("deny", _)), (.abstained, .abstained):
            break
        default:
            Issue.record("Expected \(resolution) but received \(result.outcome)")
        }
        guard case let .recorded(reference) = result.origin else {
            Issue.record("Expected a recorded resolution")
            return
        }
        let records = invocation.snapshot().records
        let point = try #require(records.first { $0.identity == reference.identity })
        #expect(point.kind == .point)
        #expect(point.category == resolution.rawValue)
        #expect(point.start == result.trace.first { $0.stage == .resolved }?.position)
        guard case let .recorded(completion) = result.governingRule else {
            Issue.record("Expected the governing evaluation alongside the mapped result")
            return
        }
        #expect(point.after == completion.identity)
        let rule = try #require(records.first { $0.identity == completion.identity })
        #expect(rule.identity.is(SpecificationRuleStage.self))
        #expect(rule.site == DecisionResolutionStage.acceptancePolicySite)
        #expect(rule.kind == .completed)
        let expected: SpecificationRuleCategory = resolution == .accepted ? .satisfied : .unsatisfied
        #expect(rule.category == expected.rawValue)
        let policy = try #require(result.specificationTrace.first { $0.name == "acceptance policy" })
        let evaluation = try #require(result.specificationTrace.first { $0.id == policy.parentID })
        #expect(rule.start == evaluation.startPosition)
        #expect(rule.end == evaluation.completionPosition)
        #expect(rule.parent == nil)
        #expect(records.contains { $0.parent == rule.identity && $0.start == policy.startPosition })
        #expect(!String(describing: records).contains("private"))
    }

    @Test func equalChoicesKeepDistinctOriginsAcrossTasks() async throws {
        let session = TraceSession()
        let first = session.invocation()
        let second = session.invocation()
        let shared = engine(0.49)
        async let left = run(shared, in: first)
        async let right = run(shared, in: second)
        let (a, b) = try await (left, right)
        #expect(a.value == b.value)
        guard case let .recorded(x) = a.origin, case let .recorded(y) = b.origin else {
            Issue.record("Both invocations should reach resolution")
            return
        }
        #expect(x != y)
        #expect(first.owns(x.identity))
        #expect(!first.owns(y.identity))
        #expect(second.owns(y.identity))
        #expect(!second.owns(x.identity))
        for (invocation, result, origin) in [(first, a, x), (second, b, y)] {
            guard case let .recorded(rule) = result.governingRule else {
                Issue.record("Expected a governing rule for each choice")
                return
            }
            #expect(invocation.owns(rule.identity))
            let records = invocation.snapshot().records
            let point = try #require(records.first { $0.identity == origin.identity })
            #expect(point.kind == .point)
            #expect(point.after == rule.identity)
            let evaluation = try #require(records.first { $0.identity == rule.identity })
            #expect(evaluation.kind == .completed)
            #expect(evaluation.site == DecisionResolutionStage.acceptancePolicySite)
        }
    }

    @Test func diagnosticLossKeepsTheTypedFallback() async throws {
        let full = TraceSession(capacity: 0)
        let closed = TraceSession()
        let prefix = closed.close()
        for (session, loss) in [(full, TraceLoss.capacity), (closed, .closed), (.disabled(), .disabled)] {
            let result = try await run(engine(0.49), in: session.invocation())
            guard case .fallback("deny", _) = result.outcome else {
                Issue.record("Expected a fallback")
                return
            }
            #expect(result.governingRule == .lost(loss))
            #expect(result.origin == .lost(loss))
            #expect(result.trace.last?.detail == "fallback")
            #expect(session.snapshot().records.isEmpty)
        }
        #expect(full.snapshot().lossCount > 0)
        #expect(closed.snapshot() == prefix)
        let session = TraceSession()
        let off = try await run(engine(0.49, mode: .disabled), in: session.invocation())
        #expect(off.value == "deny")
        #expect(off.governingRule == .lost(.disabled))
        #expect(off.origin == .lost(.disabled))
        #expect(off.orderedTrace.records.isEmpty)
        #expect(session.snapshot().records.isEmpty)
    }

    @Test func resolutionLossPreservesTheCompletedPolicy() async throws {
        let shared = engine(0.49)
        let baseline = TraceSession().invocation()
        _ = try await run(shared, in: baseline)
        let capacity = baseline.snapshot().records.count - 1
        let invocation = TraceSession(capacity: capacity).invocation()
        let result = try await run(shared, in: invocation)
        #expect(result.value == "deny")
        #expect(result.origin == .lost(.capacity))
        guard case let .recorded(completion) = result.governingRule else {
            Issue.record("Loss at resolution must retain the completed evaluation")
            return
        }
        let snapshot = invocation.snapshot()
        #expect(snapshot.records.contains { $0.identity == completion.identity && $0.kind == .completed })
        #expect(snapshot.lossCount == 1)
    }

    @Test func failureRetainsOnlyReachedRules() async throws {
        struct BackendFailure: Error {}
        let invocation = TraceSession().invocation()
        let failing = DecisionEngine(backend: ClosureDecisionBackend { _ in throw BackendFailure() })
        await #expect(throws: BackendFailure.self) {
            try await run(failing, in: invocation)
        }
        let records = invocation.snapshot().records
        #expect(records.contains {
            $0.identity.is(SpecificationRuleStage.self) && $0.category == SpecificationRuleCategory.failed.rawValue
        })
        #expect(!records.contains { $0.identity.is(DecisionResolutionStage.self) })
    }
}
