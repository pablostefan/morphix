import { app } from '@azure/functions';
import { createHandler } from './azure.mjs';
import { BlobServiceClient } from '@azure/storage-blob';
import { createEvidence } from './azure-evidence.mjs';

// Evidence storage is optional. A storage misconfiguration disables it and keeps the review API online.
// The log never includes the error message: a connection string parser could echo its input.
function optionalEvidence(env) {
  if (!env.MORPHIX_EVIDENCE_CONTAINER) return undefined;
  try {
    const storage = BlobServiceClient.fromConnectionString(env.AzureWebJobsStorage);
    return createEvidence(env, storage.getContainerClient(env.MORPHIX_EVIDENCE_CONTAINER));
  } catch {
    console.error('review_evidence_disabled: invalid storage, retention or repository configuration');
    return undefined;
  }
}

const evidence = optionalEvidence(process.env);
if (evidence) {
  app.timer('cleanupReviewEvidence', {
    schedule: '0 15 3 * * *',
    handler: () => evidence.sweep(),
  });
}

app.http('review', {
  authLevel: 'anonymous', // Invitations and the issuer use distinct Bearer credentials.
  methods: ['GET', 'POST'],
  route: '{*path}',
  handler: createHandler(process.env, undefined, evidence),
});
