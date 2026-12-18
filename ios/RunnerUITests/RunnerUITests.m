@import XCTest;
@import patrol;
@import ObjectiveC.runtime;

// Patrol iOS UI-test runner (patrol 4.11.0 native iOS setup).
// Requires a RunnerUITests UI-testing target in Runner.xcodeproj that
// includes this file, with bundle id com.hutatsu.app.RunnerUITests and
// TEST_TARGET_NAME=Runner, plus `pod install`. See patrol_test/README.md.
// The target is intentionally not hand-edited into project.pbxproj from
// a machine without Xcode; create it in Xcode once, then this file and
// the Podfile entry wire it up.
PATROL_INTEGRATION_TEST_IOS_RUNNER(RunnerUITests)
