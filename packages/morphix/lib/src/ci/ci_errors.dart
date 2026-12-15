/// Known failure codes of `morphix ci`. Each one carries the fix, so the PR
/// comment, the job summary and the Studio can show the same action.
enum MorphixCiCode {
  configMissing(
    'MX-101',
    'morphix.yaml was not found.',
    'Run "dart run morphix init" at the repository root, or pass --config.',
  ),
  configInvalid(
    'MX-102',
    'morphix.yaml has an invalid value.',
    'Fix the key named above. "dart run morphix doctor" checks the file.',
  ),
  catalogGenerationFailed(
    'MX-105',
    'Generating the catalog from the annotations failed.',
    'Read the message above: annotate widgets with @Morphix(), or fix '
        'widgets_dirs in morphix.yaml. "dart run morphix generate" shows the '
        'same error locally.',
  ),
  buildFailed(
    'MX-201',
    'flutter build web failed.',
    'Open the build log above; the same command fails locally with '
        '"flutter build web" in the catalog.',
  ),
  baseUnavailable(
    'MX-202',
    'No Base build to compare against.',
    'Run Morphix once on the default branch so its build is published, or '
        'set diff.base_build: local.',
  ),
  baseBuildFailed(
    'MX-203',
    'Building the Base commit failed.',
    'The base branch must build on its own. Check the log of the Base build '
        'step.',
  ),
  diffFailed(
    'MX-204',
    'The visual diff runner failed.',
    'Check that Node.js 20+ is installed and that Chromium can be '
        'downloaded, then re-run the job.',
  ),
  toolMissing(
    'MX-205',
    'A required command is not installed.',
    'Install the command named above on the runner, or use the Morphix '
        'template for your CI, which installs it.',
  ),
  invalidStories(
    'MX-206',
    'Some stories fail an assert of the widget constructor.',
    'They were left out of the preview and the diff. Fix the values in '
        "@Morphix(args: ...) or drop the story with @Morphix(skipStories: "
        "['Name']).",
  ),
  captureFailed(
    'MX-207',
    'Flutter failed to render or confirm the pull request preview.',
    'Check the affected stories and use @MorphixPage for full screens.',
  ),
  fuzzFailed(
    'MX-251',
    'The knob fuzz failed or did not finish.',
    'Check the log of the knob fuzz step; the visual diff still ran. The '
        'same test runs locally with "flutter test '
        'test/morphix_knob_fuzz_test.dart" in .dart_tool/morphix/catalog.',
  ),
  fuzzFindings(
    'MX-252',
    'The knob fuzz found layout problems.',
    'Fix the overflow or layout error named above, or approve with the '
        'label named in diff.approval_label (GitHub also accepts "/morphix '
        'approve"). The approval also accepts the visual changes of the pull '
        'request. Set fuzz.gate: warn to only report them.',
  ),
  fuzzTruncated(
    'MX-253',
    'The knob fuzz hit its limit; the result is partial.',
    'Raise fuzz.max_stories, fuzz.max_cases or fuzz.timeout_seconds, or '
        'keep fuzz.scope: changed.',
  ),
  publishFailed(
    'MX-301',
    'Publishing the previews failed.',
    'Check the destination credentials and permissions named above.',
  ),
  ghPagesPermission(
    'MX-302',
    'Could not push to the gh-pages branch.',
    'Give the job "contents: write" permission, or switch previews.target '
        'to bucket or artifact.',
  ),
  bucketCredentials(
    'MX-303',
    'Bucket credentials are missing or were rejected.',
    'Configure OIDC or the provider credentials (see the bucket section of '
        'docs/ci.md).',
  ),
  forkPullRequest(
    'MX-304',
    'Pull request from a fork: previews were built but not published.',
    'Forks get a read-only token. A maintainer can re-run the job from a '
        'branch of this repository.',
  ),
  pruneFailed(
    'MX-305',
    'Removing the previews of closed pull requests failed; this preview '
        'was published normally.',
    'Check that the token can read pull requests ("pull-requests: read") '
        'and push to the destination. "dart run morphix ci prune --dry-run" '
        'lists what would be removed; previews.prune_on_run: false turns '
        'the automatic prune off.',
  ),
  siteSizeWarning(
    'MX-306',
    'The published preview site is close to the GitHub Pages limit (1 GB).',
    'Close or merge old pull requests (their previews are pruned on the '
        'next run), keep previews.share_runtime on, or switch '
        'previews.target to bucket. previews.size_warn_mb sets the '
        'threshold.',
  ),
  feedbackPermission(
    'MX-401',
    'Could not write the PR comment or status.',
    'GitHub: grant "pull-requests: write" and "checks: write". Azure '
        'DevOps: allow the build service to contribute to pull requests. '
        'GitLab: set MORPHIX_GITLAB_TOKEN with the api scope.',
  ),
  feedbackUnsupported(
    'MX-402',
    'This CI has no PR integration in Morphix yet.',
    'Previews were published; the link is in the job log and in '
        '.morphix/report.json.',
  ),
  visualChanges(
    'MX-501',
    'Visual changes need review.',
    'Review them in Morphix Studio, then approve with the label named in '
        'diff.approval_label (GitHub also accepts "/morphix approve").',
  ),
  figmaAccess(
    'MX-601',
    'Figma token missing or without access.',
    'Set the environment variable named in figma.token_env with a token '
        'that can read the file (scope file_content:read).',
  ),
  figmaRateLimited(
    'MX-602',
    'Figma API rate limit reached.',
    'Re-run later; the reference is cached per file version.',
  ),
  figmaNodeNotFound(
    'MX-603',
    'Figma node not found.',
    'Check the figmaUrl (node-id) of the component named above.',
  ),
  figmaDivergence(
    'MX-604',
    'Figma divergences need review.',
    'Review them in Morphix Studio, then approve with the label named in '
        'diff.approval_label (GitHub also accepts "/morphix approve"). The '
        'approval also accepts the visual changes of the pull request.',
  ),
  aiKeyMissing(
    'MX-701',
    'AI provider key missing.',
    'Set the environment variable named in ai.api_key_env, or clear '
        'ai.model.',
  ),
  aiProviderFailed(
    'MX-702',
    'The AI provider failed or hit a limit.',
    'The deterministic explanation is shown instead; re-run later or check '
        'the provider quota.',
  ),
  aiOutputInvalid(
    'MX-703',
    'The AI output was invalid and was discarded.',
    'Nothing to do, the deterministic explanation is shown; report it if it '
        'repeats.',
  ),
  explainFailed(
    'MX-704',
    'The code explanation failed.',
    'Check the log of the explanation step; the visual diff still ran.',
  ),
  tokenCheckFailed(
    'MX-705',
    'The design-token check failed.',
    'Check the log of the explanation step; the explanation and the visual '
        'diff still ran.',
  ),
  graphFailed(
    'MX-801',
    'The impact analysis failed.',
    'Check the log of the graph step; the visual diff still ran.',
  ),
  governanceFailed(
    'MX-804',
    'The governance scan failed.',
    'Check governance paths, components, equivalents and the baseline report.',
  ),
  graphBaseUnavailable(
    'MX-802',
    'The Base graph is not available; the structural graph of the Head is '
        'used.',
    'Run Morphix on the default branch so its graph is published.',
  ),
  affectedScopeFallback(
    'MX-803',
    '`diff.scope: affected` needs the impact graph; the visual diff ran with '
        '`auto` instead.',
    'Enable `graph` in morphix.yaml, or check the MX-801 note of the graph '
        'step.',
  ),
  impactCenterFailed(
    'MX-851',
    'Updating the Impact Center snapshot failed.',
    'Check the log of the Impact Center step; the preview and visual diff '
        'still ran.',
  ),
  cutRefUnavailable(
    'MX-852',
    'The RC cut reference or snapshot is not available.',
    'Fetch all Git tags and branches (fetch-depth: 0) or pass --from and '
        '--to with valid Git refs.',
  ),
  teamsNotifyFailed(
    'MX-853',
    'Sending the Microsoft Teams notification failed.',
    'Check that the environment variable named in '
        'impact_center.notifications.teams.webhook_env holds a valid HTTPS '
        'Teams Workflow webhook URL.',
  ),
  a11yFailed(
    'MX-901',
    'The VoiceOver reading failed or did not finish.',
    'Check the log of the test step. The same test runs locally with '
        '"flutter test test/morphix_a11y_test.dart" in '
        '.dart_tool/morphix/catalog.',
  ),
  a11yFindings(
    'MX-902',
    'The pull request introduces VoiceOver problems.',
    'Fix the problem named above, or approve with the label named in '
        'diff.approval_label (GitHub also accepts "/morphix approve"). The '
        'approval also accepts the visual changes of the pull request. Set '
        'a11y.gate: warn to only report them.',
  ),
  a11yBaseUnavailable(
    'MX-903',
    'The Base VoiceOver reading is not available; every finding of the Head '
        'is shown and none blocks.',
    'Run Morphix with a11y enabled on the default branch so its reading is '
        'published.',
  ),

  // This optional report is validated before it is added to the preview.
  analyticsInvalid(
    'MX-904',
    'The test analytics report is missing or invalid; it was not published.',
    'Generate build/morphix/analytics.json with the Morphix analytics test '
        'helpers and keep it within the supported schema and 1 MiB limit.',
  ),
  governanceInvalid(
    'MX-905',
    'Governance history is missing or invalid and was not published.',
    'Provide build/morphix/governance-history.json with consecutive reports '
        'from the same policy and scope, up to 5 MiB.',
  );

  const MorphixCiCode(this.code, this.title, this.fix);

  final String code;
  final String title;
  final String fix;
}

class MorphixCiError implements Exception {
  MorphixCiError(this.code, {this.detail = ''});

  factory MorphixCiError.of(MorphixCiCode code, {String detail = ''}) =>
      MorphixCiError(code, detail: detail);

  final MorphixCiCode code;
  final String detail;

  /// One-line message: `MX-201: flutter build web failed. <detail>`.
  String get message =>
      '${code.code}: ${code.title}${detail.isEmpty ? '' : ' $detail'}';

  @override
  String toString() => '$message\nFix: ${code.fix}';
}
