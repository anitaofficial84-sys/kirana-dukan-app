# CI test policy and SDK baseline

## Flutter SDK baseline
- Pin: Flutter 3.50.3.
- Evidence: successful GitHub Actions Build #20, workflow run 50704457149.
- Build head commit: b4ba7af006c2235778cbcb36b3d8efb1616ef300.
- The workflow must not use a floating stable SDK.
- SDK changes require a dedicated reviewed PR, full tests, APK build/sign, manifest inspection, and physical-device smoke test.

## Test execution
- Source tests live under app_src/test and are copied into the generated Flutter workspace.
- CI removes only Flutter create's generated sample widget_test.dart because it targets a template app rather than Dukan; it does not remove committed app_src/test files.
- CI runs flutter test before APK build/sign/release.
- The current minimum test-file count is recorded in ci/min-test-files.txt.
- CI blocks a count below that floor and blocks deletion of an existing test file relative to the base branch. Intentional test-file removals require a separately reviewed change to the floor and test policy.
- Historical barcode tests existed at a93c071 but are not present in current main; the precise reason remains an open audit question.

## Reminder coverage plan (feature implementation follows Task 0 merge)
- Unit: reminder message composition and amount/balance invariance.
- Widget: reminder history rendering and duplicate reminder warning.
- Device: authorized-phone validation that the WhatsApp/SMS share sheet opens and sending remains owner initiated.
