#!/usr/bin/env node

import { open, readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const DAY_SECONDS = 24 * 60 * 60;

export function parseReviewConfig(source) {
  const lines = source.split(/\r?\n/);
  let inReview = false;
  let reviewIndent = -1;
  const values = {};

  for (const rawLine of lines) {
    const line = stripComment(rawLine);
    if (!line.trim()) continue;
    const indent = line.length - line.trimStart().length;
    const match = line.trim().match(/^([A-Za-z_][\w-]*):(?:\s+(.*))?$/);
    if (!match) continue;
    const [, key, rawValue = ''] = match;

    if (!inReview) {
      if (key === 'review' && rawValue === '' && indent === 0) {
        inReview = true;
        reviewIndent = indent;
      }
      continue;
    }
    if (indent <= reviewIndent) break;
    if (indent !== reviewIndent + 2) continue;
    if (Object.hasOwn(values, key)) throw new Error(`Duplicate review key: ${key}`);
    values[key] = parseScalar(rawValue);
  }

  if (values.enabled !== true) throw new Error('review.enabled must be true');
  if (values.provider !== 'github') throw new Error('review.provider must be github');
  if (typeof values.endpoint !== 'string') throw new Error('review.endpoint is required');
  let endpoint;
  try {
    endpoint = new URL(values.endpoint);
  } catch {
    throw new Error('review.endpoint must be a valid HTTPS URL');
  }
  if (endpoint.protocol !== 'https:' || endpoint.username || endpoint.password || endpoint.search || endpoint.hash) {
    throw new Error('review.endpoint must be an HTTPS URL without credentials, query, or fragment');
  }
  if (endpoint.pathname !== '/') throw new Error('review.endpoint must be a service origin without a path');
  let expiresIn = null;
  if (values.token_expiration !== undefined) {
    if (typeof values.token_expiration !== 'string') {
      throw new Error('review.token_expiration must be a duration such as 7d');
    }
    const duration = values.token_expiration.match(/^(\d+)d$/);
    if (!duration) throw new Error('review.token_expiration must use days, such as 7d');
    expiresIn = Number(duration[1]) * DAY_SECONDS;
    if (!Number.isSafeInteger(expiresIn) || expiresIn < 1 || expiresIn > 30 * DAY_SECONDS) {
      throw new Error('review.token_expiration must be between 1d and 30d');
    }
  }
  if (typeof values.allow_comments !== 'boolean') throw new Error('review.allow_comments must be true or false');
  if (typeof values.allow_approval !== 'boolean') throw new Error('review.allow_approval must be true or false');
  if (!values.allow_comments && !values.allow_approval) {
    throw new Error('review must allow comments, approval, or both');
  }

  return {
    endpoint: endpoint.toString().replace(/\/$/, ''),
    expiresIn,
    allowComments: values.allow_comments,
    allowApproval: values.allow_approval,
  };
}

export async function createInvite({ config, pr, repo, secret, deliveryWebhook, output, role = 'reviewer', fetchImpl = fetch }) {
  const request = validateRequest({ config, pr, repo, secret });
  if (!['reviewer', 'developer'].includes(role)) throw new Error('Role must be reviewer or developer');
  // Developers mark fixes as ready; they cannot approve or resolve.
  const developer = role === 'developer';
  const deliveryUrl = deliveryWebhook ? validateDeliveryWebhook(deliveryWebhook) : null;
  if (Boolean(output) === Boolean(deliveryUrl)) {
    throw new Error('Choose exactly one private delivery method: --output or MORPHIX_INVITE_DELIVERY_WEBHOOK');
  }
  const endpoint = `${request.config.endpoint}/api/invites`;
  let response;
  try {
    response = await fetchImpl(endpoint, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${request.secret}`,
        'content-type': 'application/json',
        accept: 'application/json',
      },
      redirect: 'error',
      body: JSON.stringify({
        pr: request.pr,
        repo: request.repo,
        expiresIn: request.config.expiresIn,
        allowComments: developer ? true : request.config.allowComments,
        allowApproval: developer ? false : request.config.allowApproval,
        ...(developer ? { role } : {}),
      }),
      signal: AbortSignal.timeout(15_000),
    });
  } catch {
    throw new Error('Invite service request failed');
  }

  if (response.status !== 201) throw new Error(`Invite service returned HTTP ${response.status}`);
  let result;
  try {
    result = await response.json();
  } catch {
    throw new Error('Invite service returned an invalid response');
  }
  if (!result || typeof result.url !== 'string' || typeof result.id !== 'string' ||
      (typeof result.expiresAt !== 'string' && result.expiresAt !== null)) {
    throw new Error('Invite service returned an incomplete response');
  }
  let inviteUrl;
  try {
    inviteUrl = new URL(result.url);
  } catch {
    throw new Error('Invite service returned an invalid invite URL');
  }
  if (inviteUrl.origin !== new URL(endpoint).origin || inviteUrl.protocol !== 'https:' ||
      inviteUrl.username || inviteUrl.password || !/^#review=[\w-]+\.[\w-]+$/.test(inviteUrl.hash)) {
    throw new Error('Invite service returned an unsafe invite URL');
  }

  if (!/^[0-9a-f-]{36}$/i.test(result.id) ||
      (result.expiresAt === null
        ? request.config.expiresIn !== null
        : !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(result.expiresAt) ||
          !Number.isFinite(Date.parse(result.expiresAt)))) {
    throw new Error('Invite service returned invalid metadata');
  }

  if (output) {
    await writePrivateFile(output, `${result.url}\n`);
  } else {
    try {
      const delivery = await fetchImpl(deliveryUrl, {
        method: 'POST',
        redirect: 'error',
        headers: { 'content-type': 'application/json', accept: 'application/json' },
        body: JSON.stringify({
          pr: request.pr,
          repo: request.repo,
          url: result.url,
          id: result.id,
          expiresAt: result.expiresAt,
        }),
        signal: AbortSignal.timeout(15_000),
      });
      if (!delivery.ok) throw new Error('delivery failed');
    } catch {
      throw new Error('Private invite delivery failed');
    }
  }
  return { id: result.id, expiresAt: result.expiresAt };
}

function validateDeliveryWebhook(raw) {
  let url;
  try {
    url = new URL(raw);
  } catch {
    throw new Error('MORPHIX_INVITE_DELIVERY_WEBHOOK must be a valid HTTPS URL');
  }
  if (url.protocol !== 'https:' || url.username || url.password) {
    throw new Error('MORPHIX_INVITE_DELIVERY_WEBHOOK must use HTTPS without credentials');
  }
  return url.toString();
}

async function writePrivateFile(path, contents) {
  let file;
  try {
    file = await open(path, 'wx', 0o600);
    await file.writeFile(contents, 'utf8');
  } catch (error) {
    if (file) await file.close();
    throw new Error(error?.code === 'EEXIST'
      ? 'Output file already exists; choose a new path'
      : 'Could not create private output file');
  }
  await file.close();
}

function validateRequest({ config, pr, repo, secret }) {
  if (!Number.isSafeInteger(pr) || pr < 1) throw new Error('PR number must be a positive integer');
  if (typeof repo !== 'string' || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo)) {
    throw new Error('Repository must use owner/name format');
  }
  if (typeof secret !== 'string' || !secret.trim()) throw new Error('MORPHIX_INVITE_SECRET is required');
  return { config, pr, repo, secret };
}

function stripComment(line) {
  let quote = null;
  for (let index = 0; index < line.length; index++) {
    const char = line[index];
    if (quote) {
      if (char === quote && line[index - 1] !== '\\') quote = null;
    } else if (char === '"' || char === "'") {
      quote = char;
    } else if (char === '#') {
      return line.slice(0, index);
    }
  }
  return line;
}

function parseScalar(raw) {
  const value = raw.trim();
  if (value === 'true') return true;
  if (value === 'false') return false;
  if (value.length > 1 && ((value[0] === '"' && value.at(-1) === '"') || (value[0] === "'" && value.at(-1) === "'"))) {
    return value.slice(1, -1);
  }
  return value;
}

function parseArgs(args) {
  const parsed = { configPath: 'morphix.yaml', pr: Number(process.env.PR_NUMBER), output: null, role: process.env.INVITE_ROLE || 'reviewer' };
  for (let index = 0; index < args.length; index++) {
    const arg = args[index];
    if (arg === '--config') parsed.configPath = args[++index];
    else if (arg === '--pr') parsed.pr = Number(args[++index]);
    else if (arg === '--output') parsed.output = args[++index];
    else if (arg === '--role') parsed.role = args[++index];
    else throw new Error(`Unknown argument: ${arg}`);
  }
  if (!Number.isSafeInteger(parsed.pr) || parsed.pr < 1) throw new Error('Pass --pr with a positive PR number');
  return parsed;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  let source;
  try {
    source = await readFile(args.configPath, 'utf8');
  } catch {
    throw new Error('Could not read Morphix configuration');
  }
  const config = parseReviewConfig(source);
  const metadata = await createInvite({
    config,
    pr: args.pr,
    repo: process.env.GITHUB_REPOSITORY,
    secret: process.env.MORPHIX_INVITE_SECRET,
    deliveryWebhook: process.env.MORPHIX_INVITE_DELIVERY_WEBHOOK,
    output: args.output ? resolve(args.output) : null,
    role: args.role,
  });
  const validity = metadata.expiresAt
    ? `expires ${metadata.expiresAt} or when the PR closes`
    : 'valid until the PR closes';
  process.stdout.write(`Invite created (ID ${metadata.id}; ${validity}).`);
  if (args.output) process.stdout.write(` Private URL saved to ${args.output}.`);
  else process.stdout.write(' Delivered to the private webhook.');
  process.stdout.write('\n');
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main().catch((error) => {
    process.stderr.write(`${error.message}\n`);
    process.exitCode = 1;
  });
}
