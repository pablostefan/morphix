import { app } from '@azure/functions';
import { createHandler } from './azure.mjs';

app.http('review', {
  authLevel: 'anonymous', // Invitations and the issuer use distinct Bearer credentials.
  methods: ['GET', 'POST'],
  route: '{*path}',
  handler: createHandler(process.env),
});
