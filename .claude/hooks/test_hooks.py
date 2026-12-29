#!/usr/bin/env python3
"""Tests for the hooks. Run: python3 .claude/hooks/test_hooks.py

Each hook is started the way Claude Code starts it: a process fed one JSON event on stdin. State
goes to a temporary folder (SWITCHER3W_HOOK_STATE) and, where a repository is needed, to a
temporary one (SWITCHER3W_HOOK_ROOT), so nothing here can leave a stamp or a verification that
the real guards would believe. `gh` is replaced by a stub on PATH: no test touches the network.
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import guard_bash  # noqa: E402
import record_tests  # noqa: E402

SHA = "5bff6488ccf28ef1c5c9f32a88b9be6402c1fd8a"

SWIFT_SUB_SUITE = """Test Suite 'CapitalCorrectionTests' started at 2026-12-11 16:05:01.100.
Test Suite 'CapitalCorrectionTests' passed at 2026-12-11 16:05:01.200.
\t Executed 6 tests, with 0 failures (0 unexpected) in 0.012 (0.012) seconds
"""
SWIFT_TOTAL = """Test Suite 'Switcher3wPackageTests.xctest' passed at 2026-12-11 16:05:21.000.
\t Executed 207 tests, with 1 test skipped and 0 failures (0 unexpected) in 19.771 (19.787) seconds
Test Suite 'All tests' passed at 2026-12-11 16:05:21.000.
\t Executed 207 tests, with 1 test skipped and 0 failures (0 unexpected) in 19.771 (19.787) seconds
"""
SWIFT_FAILED = """Test Suite 'TypoGuardTests' failed at 2026-12-11 16:05:02.000.
\t Executed 9 tests, with 2 failures (0 unexpected) in 0.020 (0.020) seconds
Test Suite 'All tests' failed at 2026-12-11 16:05:21.000.
\t Executed 207 tests, with 2 failures (0 unexpected) in 19.771 (19.787) seconds
"""
# Two bundles, as `swift test` prints them since the licence tests got their own target.
SWIFT_LICENCE_BUNDLE = """Test Suite 'All tests' started at 2026-12-29 16:27:06.072.
Test Suite 'Switcher3wLicenceTests.xctest' passed at 2026-12-29 16:27:06.078.
\t Executed 12 tests, with 0 failures (0 unexpected) in 0.004 (0.006) seconds
Test Suite 'All tests' passed at 2026-12-29 16:27:06.078.
\t Executed 12 tests, with 0 failures (0 unexpected) in 0.004 (0.007) seconds
"""
SWIFT_CORE_BUNDLE = """Test Suite 'All tests' started at 2026-12-29 16:27:06.161.
Test Suite 'Switcher3wCoreTests.xctest' passed at 2026-12-29 16:27:26.130.
\t Executed 242 tests, with 1 test skipped and 0 failures (0 unexpected) in 19.943 (19.968) seconds
Test Suite 'All tests' passed at 2026-12-29 16:27:26.131.
\t Executed 242 tests, with 1 test skipped and 0 failures (0 unexpected) in 19.943 (19.969) seconds
"""
SWIFT_CORE_STARTED = """Test Suite 'All tests' started at 2026-12-29 16:27:06.161.
Test Suite 'TypoGuardTests' passed at 2026-12-29 16:27:07.000.
\t Executed 9 tests, with 0 failures (0 unexpected) in 0.020 (0.020) seconds
"""
DOTNET_PASSED = "Passed!  - Failed:     0, Passed:   359, Skipped:     0, Total:   359, Duration: 13 s"
DOTNET_FAILED = "Failed!  - Failed:     2, Passed:   357, Skipped:     0, Total:   359, Duration: 13 s"


class HookCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="hooks-test-")
        self.state = os.path.join(self.tmp, "state")
        self.env = dict(os.environ, SWITCHER3W_HOOK_STATE=self.state)
        self.env.pop("SWITCHER3W_HOOK_ROOT", None)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_hook(self, script, event, raw=None):
        out = subprocess.run([sys.executable, os.path.join(HERE, script)],
                             input=raw if raw is not None else json.dumps(event),
                             capture_output=True, text=True, env=self.env, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(out.stderr, "")
        return json.loads(out.stdout)["hookSpecificOutput"] if out.stdout.strip() else None

    def state_file(self, name):
        path = os.path.join(self.state, name)
        if not os.path.exists(path):
            return None
        with open(path) as f:
            return f.read()

    def stub_gh(self, body):
        """Put a `gh` that runs `body` (sh) first on PATH."""
        bin_dir = os.path.join(self.tmp, "bin")
        os.makedirs(bin_dir, exist_ok=True)
        path = os.path.join(bin_dir, "gh")
        with open(path, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)
        self.env["PATH"] = bin_dir + os.pathsep + self.env.get("PATH", "")


class RecordTests(HookCase):
    def setUp(self):
        super().setUp()
        # A root of its own, with no Package.swift unless a test writes one: the repository's own
        # declares the real number of test bundles, which the fixtures here do not all have.
        self.env["SWITCHER3W_HOOK_ROOT"] = self.tmp

    def ran(self, command, output):
        self.run_hook("record_tests.py", {"tool_input": {"command": command},
                                          "tool_response": {"stdout": output, "stderr": ""}})

    def test_whole_swift_suite_is_stamped_with_the_total(self):
        self.ran("swift test", SWIFT_SUB_SUITE + SWIFT_TOTAL)
        self.assertIn("Executed 207 tests", self.state_file("tests-swift.ok"))
        self.assertIn("stamped tests-swift.ok", self.state_file("hooks.log"))

    def test_a_passing_sub_suite_alone_is_not_a_pass(self):
        # what `swift test | head -5` shows; this is the case the first version stamped
        self.ran("swift test | head -5", SWIFT_SUB_SUITE)
        self.assertIsNone(self.state_file("tests-swift.ok"))
        self.assertIn("no stamp", self.state_file("hooks.log"))

    def test_the_tail_of_a_whole_run_is_a_pass(self):
        self.ran("swift test 2>&1 | tail -4", SWIFT_TOTAL)
        self.assertIn("Executed 207 tests", self.state_file("tests-swift.ok"))

    def test_the_count_is_the_one_under_all_tests(self):
        # seen live: the command went on to print an older stamp after the test output
        self.ran("swift test; cat .claude/state/tests-swift.ok",
                 SWIFT_SUB_SUITE + SWIFT_TOTAL + "2026-12-11 16:06:25  Executed 6 tests, with 0 failures\n")
        self.assertIn("Executed 207 tests", self.state_file("tests-swift.ok"))

    def test_mentioning_the_command_is_not_running_it(self):
        self.ran("echo swift test", SWIFT_TOTAL)
        self.ran("grep -rn 'swift test' CLAUDE.md", SWIFT_TOTAL)
        self.assertIsNone(self.state_file("tests-swift.ok"))

    def test_a_narrowed_run_is_not_stamped(self):
        self.ran("swift test --filter TypoGuardTests", SWIFT_TOTAL)
        self.ran("swift test --skip DictionaryQualityTests", SWIFT_TOTAL)
        self.ran("dotnet test windows/tests/Switcher3way.Core.Tests --filter Name~Typo", DOTNET_PASSED)
        self.assertIsNone(self.state_file("tests-swift.ok"))
        self.assertIsNone(self.state_file("tests-dotnet.ok"))

    def test_a_path_or_runner_argument_narrows_the_run(self):
        self.ran("swift test Tests/Switcher3wCoreTests/TypoGuardTests.swift", SWIFT_TOTAL)
        self.ran("swift test TypoGuardTests", SWIFT_TOTAL)
        self.ran("dotnet test windows/tests/Switcher3way.Core.Tests -- NUnit.Where=cat==Fast", DOTNET_PASSED)
        self.assertIsNone(self.state_file("tests-swift.ok"))
        self.assertIsNone(self.state_file("tests-dotnet.ok"))

    def test_flags_with_values_and_redirections_do_not_narrow_it(self):
        for command in ("swift test -c release --parallel", "swift test --package-path . 2>&1",
                        "swift test -Xswiftc -warnings-as-errors > /dev/null"):
            self.assertTrue(record_tests.runs_suite(command, "swift"), command)
        self.assertTrue(record_tests.runs_suite(
            "dotnet test windows/tests/Switcher3way.Core.Tests -c Release", "dotnet"))

    def test_the_program_may_be_named_by_path_or_through_xcrun(self):
        self.ran("/usr/bin/swift test", SWIFT_TOTAL)
        self.assertIsNotNone(self.state_file("tests-swift.ok"))
        self.assertTrue(record_tests.runs_suite("xcrun swift test", "swift"))
        self.assertTrue(record_tests.runs_suite("/usr/local/share/dotnet/dotnet test x", "dotnet"))

    def test_the_stamp_keeps_the_skipped_count(self):
        self.ran("swift test", SWIFT_TOTAL)
        self.assertIn("Executed 207 tests, with 1 test skipped and 0 failures (All tests)",
                      self.state_file("tests-swift.ok"))

    def test_a_failure_anywhere_is_not_stamped(self):
        self.ran("swift test", SWIFT_SUB_SUITE + SWIFT_FAILED)
        self.ran("swift test", SWIFT_FAILED + SWIFT_TOTAL)
        self.ran("dotnet test windows/tests/Switcher3way.Core.Tests", DOTNET_FAILED)
        self.ran("dotnet test windows/tests/Switcher3way.Core.Tests",
                 "Program.cs(3,1): error CS1002: ; expected\n" + DOTNET_PASSED)
        self.assertIsNone(self.state_file("tests-swift.ok"))
        self.assertIsNone(self.state_file("tests-dotnet.ok"))

    def test_dotnet_behind_an_assignment_and_a_cd(self):
        self.ran("cd windows && DOTNET_ROLL_FORWARD=LatestMajor dotnet test tests/Switcher3way.Core.Tests",
                 DOTNET_PASSED)
        self.assertIn("Passed:   359", self.state_file("tests-dotnet.ok"))

    def test_both_suites_in_one_command(self):
        self.ran("swift test && dotnet test windows/tests/Switcher3way.Core.Tests",
                 SWIFT_TOTAL + DOTNET_PASSED)
        self.assertIsNotNone(self.state_file("tests-swift.ok"))
        self.assertIsNotNone(self.state_file("tests-dotnet.ok"))

    def test_zero_tests_is_not_a_pass(self):
        self.assertIsNone(record_tests.swift_pass(
            "Test Suite 'All tests' passed at x.\n\t Executed 0 tests, with 0 failures (0 unexpected)"))

    def test_every_bundle_is_summed(self):
        self.assertEqual(record_tests.swift_pass(SWIFT_LICENCE_BUNDLE + SWIFT_CORE_BUNDLE, bundles=2),
                         "Executed 254 tests, with 1 test skipped and 0 failures (All tests, 2 bundles: 12 + 242)")

    def test_the_first_bundle_alone_is_not_the_suite(self):
        # The 12 licence tests passed and the core bundle never reported: cut off, or crashed.
        self.assertIsNone(record_tests.swift_pass(SWIFT_LICENCE_BUNDLE, bundles=2))
        self.assertIsNone(record_tests.swift_pass(SWIFT_LICENCE_BUNDLE + SWIFT_CORE_STARTED, bundles=2))
        self.assertIsNone(record_tests.swift_pass(
            SWIFT_LICENCE_BUNDLE + SWIFT_CORE_STARTED + "error: Exited with signal code 11\n", bundles=2))

    def test_a_later_bundle_failing_is_not_stamped(self):
        self.assertIsNone(record_tests.swift_pass(SWIFT_LICENCE_BUNDLE + SWIFT_FAILED, bundles=2))

    def test_the_bundle_count_comes_from_package_swift(self):
        with open(os.path.join(self.tmp, "Package.swift"), "w") as f:
            f.write('.testTarget(name: "A")\n.testTarget(name: "B")\n')
        self.ran("swift test", SWIFT_LICENCE_BUNDLE)
        self.assertIsNone(self.state_file("tests-swift.ok"))
        self.ran("swift test", SWIFT_LICENCE_BUNDLE + SWIFT_CORE_BUNDLE)
        self.assertIn("254 tests", self.state_file("tests-swift.ok"))

    def test_a_crash_is_logged_and_does_not_fail_the_command(self):
        self.run_hook("record_tests.py", None, raw="not json")
        self.assertIn("record_tests: error:", self.state_file("hooks.log"))
        self.assertIsNotNone(self.state_file("ran-record_tests"))


class GuardBash(HookCase):
    def decide(self, command):
        return self.run_hook("guard_bash.py", {"tool_input": {"command": command}})

    def test_running_the_dmg_script_asks(self):
        for command in ("./create_dmg.sh --help", "bash create_dmg.sh",
                        "SKIP_NOTARIZE=1 bash create_dmg.sh", "cd ~/x && ./create_dmg.sh",
                        "echo | xargs ./create_dmg.sh", "time bash -x '/a b/create_dmg.sh'"):
            decision = self.decide(command)
            self.assertIsNotNone(decision, command)
            self.assertEqual(decision["permissionDecision"], "ask", command)
        self.assertIn("guard_bash: ask:", self.state_file("hooks.log"))

    def test_reading_the_dmg_script_does_not(self):
        for command in ("cat create_dmg.sh", "grep -n notarize create_dmg.sh",
                        "sed -n 1,40p create_dmg.sh", "git log -- create_dmg.sh", "ls"):
            self.assertIsNone(self.decide(command), command)
        self.assertIsNotNone(self.state_file("ran-guard_bash"))

    def test_merge_is_recognised_wherever_the_flags_are(self):
        target = guard_bash.merge_target
        self.assertEqual(target("gh pr merge"), (None, None))
        self.assertEqual(target("gh pr merge 148 --squash --delete-branch"), ("148", None))
        self.assertEqual(target("gh pr merge --squash claude-guards"), ("claude-guards", None))
        self.assertEqual(target("gh -R owner/repo pr merge 148"), ("148", "owner/repo"))
        self.assertEqual(target("gh pr merge 148 --repo=owner/repo"), ("148", "owner/repo"))
        self.assertEqual(target("gh pr merge --subject 'one two' -b body 148"), ("148", None))
        self.assertEqual(target("git push && gh pr merge 7 --merge"), ("7", None))
        self.assertEqual(target("GH_REPO=owner/repo gh pr merge 149"), ("149", "owner/repo"))
        self.assertEqual(target("GH_REPO=a/b gh -R owner/repo pr merge 149"), ("149", "owner/repo"))
        self.assertEqual(target("/opt/homebrew/bin/gh pr merge 149"), ("149", None))

    def test_other_gh_commands_are_not_merges(self):
        for command in ("gh pr view 148", "gh pr list", "gh pr create --title 'pr merge'",
                        "echo gh pr merge", "gh release list", "git merge main"):
            self.assertIsNone(guard_bash.merge_target(command), command)

    def test_merge_asks_about_the_commit_github_holds(self):
        # the stub answers only when asked about the selector that was given
        self.stub_gh('[ "$1 $2 $3" = "pr view claude-guards" ] && echo ' + SHA)
        decision = self.decide("gh pr merge claude-guards --squash")
        self.assertEqual(decision["permissionDecision"], "ask")
        self.assertIn(SHA[:9], decision["permissionDecisionReason"])

    def test_merge_with_a_verification_on_record_is_let_through(self):
        self.stub_gh("echo " + SHA)
        os.makedirs(self.state)
        open(os.path.join(self.state, "verified-" + SHA), "w").close()
        self.assertIsNone(self.decide("gh -R owner/repo pr merge 148 --squash"))
        self.assertIn("has a verification on record", self.state_file("hooks.log"))

    def test_merge_asks_when_the_commit_cannot_be_found(self):
        self.stub_gh("exit 1")
        decision = self.decide("gh pr merge 148")
        self.assertEqual(decision["permissionDecision"], "ask")
        self.assertIn("Could not work out", decision["permissionDecisionReason"])


class GuardTasks(HookCase):
    """Needs a repository whose core differs from origin/main, so it makes one."""

    TASKS = "openspec/changes/some-change/tasks.md"
    CORE = "Sources/Switcher3wCore/NWayResolver.swift"

    def setUp(self):
        super().setUp()
        self.root = os.path.join(self.tmp, "repo")
        self.env["SWITCHER3W_HOOK_ROOT"] = self.root
        for rel, text in ((self.CORE, "// core\n"), (self.TASKS, "- [ ] 1.1 Run the suite\n"),
                          ("README.md", "readme\n")):
            self.write(rel, text)
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-q", "-m", "base")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")

    def git(self, *args):
        subprocess.run(["git"] + list(args), cwd=self.root, check=True, capture_output=True)

    def write(self, rel, text, age=0):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        if age:
            os.utime(path, (time.time() - age, time.time() - age))

    def stamp(self, name, age=0):
        os.makedirs(self.state, exist_ok=True)
        path = os.path.join(self.state, name)
        open(path, "w").close()
        os.utime(path, (time.time() - age, time.time() - age))

    def tick(self, path=None):
        return self.run_hook("guard_tasks.py", {
            "tool_name": "Edit",
            "tool_input": {"file_path": os.path.join(self.root, path or self.TASKS),
                           "old_string": "- [ ] 1.1 Run the suite",
                           "new_string": "- [x] 1.1 Run the suite"}})

    def test_tick_is_refused_when_the_core_changed_and_nothing_ran(self):
        self.write(self.CORE, "// core, changed\n")
        decision = self.tick()
        self.assertEqual(decision["permissionDecision"], "deny")
        self.assertIn("swift test", decision["permissionDecisionReason"])
        self.assertNotIn("dotnet", decision["permissionDecisionReason"])
        self.assertIn("guard_tasks: deny:", self.state_file("hooks.log"))

    def test_tick_is_refused_when_the_run_is_older_than_the_change(self):
        self.stamp("tests-swift.ok", age=600)
        self.write(self.CORE, "// core, changed after the run\n")
        self.assertEqual(self.tick()["permissionDecision"], "deny")

    def test_tick_is_allowed_after_a_run_newer_than_the_change(self):
        self.write(self.CORE, "// core, changed\n", age=600)
        self.stamp("tests-swift.ok")
        self.assertIsNone(self.tick())

    def test_each_core_needs_its_own_run(self):
        self.write(self.CORE, "// core, changed\n", age=600)
        self.write("windows/src/Switcher3way.Core/NWayResolver.cs", "// new\n", age=600)
        self.stamp("tests-swift.ok")
        decision = self.tick()
        self.assertEqual(decision["permissionDecision"], "deny")
        self.assertIn("dotnet test", decision["permissionDecisionReason"])
        self.assertNotIn("swift test", decision["permissionDecisionReason"])

    def test_tick_is_allowed_when_no_core_changed(self):
        self.write("README.md", "readme, changed\n")
        self.assertIsNone(self.tick())

    def test_only_a_tick_in_a_live_change_is_guarded(self):
        self.write(self.CORE, "// core, changed\n")
        self.assertIsNone(self.tick("openspec/changes/archive/2026-01-01-old/tasks.md"))
        self.assertIsNone(self.tick("docs/tasks.md"))
        unticked = self.run_hook("guard_tasks.py", {
            "tool_name": "Edit",
            "tool_input": {"file_path": os.path.join(self.root, self.TASKS),
                           "old_string": "Run the suite", "new_string": "Run the whole suite"}})
        self.assertIsNone(unticked)


if __name__ == "__main__":
    unittest.main(verbosity=1)
