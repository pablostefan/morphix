import { cycleFolder, evidencePrefix, pullState } from './worker.mjs';

const day = 86400000;

export function createEvidence(settings, container) {
  const repo = settings.REPOSITORY;
  const days = Number(settings.MORPHIX_EVIDENCE_IDLE_DAYS ?? 30);
  if (!Number.isSafeInteger(days) || days < 1 || days > 365 || !/^[\w.-]+\/[\w.-]+$/.test(repo)) {
    throw new Error('Invalid evidence retention or repository');
  }

  async function cleanup(pr) {
    const prefix = evidencePrefix(repo, pr);
    // Snapshot before querying GitHub. A delayed close must never erase a new cycle.
    const blobs = [];
    for await (const blob of container.listBlobsFlat({ prefix })) {
      if (/^[\w-]+\/[a-f0-9]{64}\.png$/.test(blob.name.slice(prefix.length))) blobs.push(blob);
    }
    if (!blobs.length) return { deleted: 0 };
    const { pull, cycle } = await pullState(settings, pr);
    const updated = Date.parse(pull.updatedAt);
    if (!Number.isFinite(updated)) throw new Error('Missing PR activity timestamp');
    const active = prefix + cycleFolder(cycle);
    const cutoff = Date.now() - days * day;
    let deleted = 0;
    for (const { name, properties } of blobs) {
      const client = container.getBlockBlobClient(name);
      const conditions = { ifMatch: properties.etag };
      try {
        if (pull.state !== 'OPEN' || !name.startsWith(active) ||
            (updated <= cutoff && properties.createdOn <= cutoff)) {
          if ((await client.deleteIfExists({ conditions })).succeeded) deleted++;
        } else if (properties.lastModified <= cutoff) {
          // Keep active captures ahead of the storage lifecycle fallback.
          await client.setMetadata({}, { conditions });
        }
      } catch (error) {
        if (![404, 412].includes(error.statusCode)) throw error;
      }
    }
    return { deleted };
  }

  return {
    cleanup,
    async sweep() {
      const prefix = 'evidence/' + repo + '/';
      let failures = 0;
      for await (const item of container.listBlobsByHierarchy('/', { prefix })) {
        if (item.kind !== 'prefix') continue;
        const number = item.name.slice(prefix.length, -1);
        if (!/^[1-9]\d*$/.test(number) || !Number.isSafeInteger(Number(number))) continue;
        try {
          await cleanup(Number(number));
        } catch {
          failures++;
        }
      }
      if (failures) throw new Error('Evidence cleanup failed for ' + failures + ' pull requests');
    },
    async put(key, bytes) {
      if ((await container.getProperties()).blobPublicAccess) throw new Error('Evidence requires a private container');
      try {
        await container.getBlockBlobClient(key).uploadData(bytes, {
          conditions: { ifNoneMatch: '*' },
          blobHTTPHeaders: { blobContentType: 'image/png' },
        });
      } catch (error) {
        if (error.code !== 'BlobAlreadyExists' && error.statusCode !== 412) throw error;
      }
    },
    async get(key) {
      try {
        return { body: await container.getBlockBlobClient(key).downloadToBuffer() };
      } catch (error) {
        if (error.statusCode === 404) return null;
        throw error;
      }
    },
  };
}
