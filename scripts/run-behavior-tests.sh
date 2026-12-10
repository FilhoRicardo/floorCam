#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk}"
mkdir -p "$ROOT/.build"
swiftc -parse-as-library \
  -sdk "$SDK" \
  -target arm64-apple-macosx14.0 \
  -framework PDFKit \
  "$ROOT/Sources/FloorcamCore/FixtureLiterals.swift" \
  "$ROOT/Sources/FloorcamCore/FloorcamCoreResources.swift" \
  "$ROOT/Sources/FloorcamCore/FieldToPlanMapping.swift" \
  "$ROOT/Sources/FloorcamCore/ReviewViewport.swift" \
  "$ROOT/Sources/FloorcamCore/CaptureReviewSession.swift" \
  "$ROOT/Sources/FloorcamCore/LocalPlanDocument.swift" \
  "$ROOT/Sources/FloorcamCore/SyntheticPlanPDF.swift" \
  "$ROOT/Sources/FloorcamCore/SimulatedStillCatalog.swift" \
  "$ROOT/Sources/FloorcamCore/ARKitFieldProjection.swift" \
  "$ROOT/Sources/FloorcamCore/LiveFrameAssessment.swift" \
  "$ROOT/Tests/BehaviorTestRunner/main.swift" \
  -o "$ROOT/.build/behavior-test"
"$ROOT/.build/behavior-test"