# CI test policy and SDK baseline

## Flutter SDK baseline
- The single source of truth for the Flutter SDK is the repository-root `.flutter-version` file.
- Current pin: Flutter 3.50.3.
- Evidence: successful GitHub Actions Build #20, workflow run `50704457149`, on main commit `b4ba7af006c2235778cbcb36b3d8efb1616ef300`.
- The workflow reads `.flutter-version` through `flutter-version-file`; P3-2 must reuse this same file and must not introduce a second hardcoded SDK version.
- The workflow must not use a floating stable SDK. SDK changes require a dedicated reviewed change, full tests, APK build/sign, manifest inspection, and physical-device smoke test.

## Test execution and scope
- Source tests live under `app_src/test` and are copied into the generated Flutter workspace after `flutter create`.
- CI runs the committed test inventory guard and `flutter test --reporter expanded` before APK build/sign/release.
- The reviewed minimum is two committed `*_test.dart` files. CI hard-fails below the floor and hard-fails deletion of an existing committed test relative to the base branch. Intentional removals require a separately reviewed update to the floor and policy.
- CI removes only Flutter create's generated sample `app/test/widget_test.dart`; it does not remove committed `app_src/test` files. This is a TEMPORARY workaround until P3-2 Option C commits the Android host scaffold and removes `flutter create` from CI. Remove this cleanup step in the same P3-2 workflow change; the committed scaffold should not generate the sample test.
- Current Task 0 suite covers existing app-model compatibility, a basic test-harness smoke check, and the read-only customer-balance/ledger invariant. It does not test Reminder feature implementation. Reminder message composition, reminder history, duplicate warnings, and owner-initiated share-sheet behaviour belong to the Reminder implementation phase after P3-1 Task 0 is merged.

## Barcode regression test provenance
- Historical test source existed at snapshot `a93c071` as `app_src/test/item_barcode_test.dart` (four tests: legacy item compatibility, barcode JSON round trip, legacy backup compatibility, and Store barcode lookup/blank-scan handling).
- The current `app_src/test/item_model_test.dart` is rewritten coverage, not a byte-for-byte or test-for-test restoration of that historical file. It covers current `Item.code` compatibility and backup parsing. The historical Store lookup/blank-scan cases are not yet reproduced and remain a regression-coverage gap.
- The historical `a93c071` snapshot is not in the current main commit lineage. No mainline commit explicitly deletes `app_src/test/item_barcode_test.dart`; the file was not carried into the Phase 2 mainline. The Phase 2 workflow commit `510b1e6` cleared the generated `app/test` directory and did not copy `app_src/test`, which explains why that CI workflow did not execute source tests, but does not prove an intentional deletion of the historical source file. Root cause is classified as omission during branch integration, not a confirmed deliberate removal.

## APK verification boundary
- CI verifies test execution, APK build, and APK signing. It does not install or launch the APK.
- APK install/launch validation is deferred to P3-6 device verification. A green CI run is not evidence of physical-device installation or runtime behaviour.
- The APK signing certificate SHA-256 digest must be compared with the established Build #20 baseline when signing changes are reviewed.

## Reminder coverage plan (after feature implementation begins)
- Unit: reminder message composition and amount/balance invariance.
- Widget: reminder history rendering and duplicate reminder warning.
- Device: authorized-phone validation that the WhatsApp/SMS share sheet opens and sending remains owner initiated.

## CI action/runtime deprecation maintenance (P3-1.6; non-blocking)
- Classification: maintenance follow-up, not a P3-1 Task 0 merge blocker. Run #25 passed all five Flutter tests with zero skipped, built and signed the APK, and matched the established signing-certificate SHA-256. The observed action/runtime deprecation notices did not cause functional failures.
- Scope: deliberately migrate `actions/checkout@v4` to `actions/checkout@v5` and `actions/setup-java@v4` to `actions/setup-java@v5` when the target versions are suitable for the repository's runner/toolchain. Treat this as a reviewed workflow change, not a pre-merge quick fix.
- Verification: run the full CI workflow after migration; verify the committed test inventory, all Flutter tests and zero skips, APK build, APK signing, and exact certificate SHA-256 match with the established baseline `45f9238293f836b2fc540fd101782f4d027e42978adc7fb4ec975a146dffbecd`. Record any action behavior or input changes and resolve regressions before considering the maintenance task complete.
- Runtime notices such as Node.js 20 action-runtime deprecation and the Node `punycode` deprecation are platform/toolchain lifecycle notices; track them here rather than changing a passing Task 0 workflow immediately.
