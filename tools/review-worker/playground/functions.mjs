import { app } from '@azure/functions';
import { createHandler } from './handler.mjs';

app.http('playgroundRequests', {
  route: 'api/playground/requests',
  methods: ['POST'],
  authLevel: 'anonymous', // Authentication is enforced by Easy Auth before the function runs.
  handler: createHandler(process.env),
});
