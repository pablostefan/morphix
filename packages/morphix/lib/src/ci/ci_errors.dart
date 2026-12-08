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
  catalogMissing(
    'MX-103',
    'The catalog app was not found.',
    'Set catalog_dir in morphix.yaml to the Flutter app that depends on '
        'morphix.',
  ),
  generateOutOfSync(
    'MX-104',
    'Generated catalog files are out of date.',
    'Run "dart run morphix generate" in the catalog and commit the result.',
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
