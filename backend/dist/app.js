import Fastify from 'fastify';
import { HttpError, badRequest } from './errors.js';
import { RoomService } from './rooms/service.js';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const UID = /^[A-Za-z0-9_-]{1,128}$/;
function uuidParam(v) {
    if (!UUID.test(v))
        throw badRequest('invalid_id');
    return v;
}
function uidParam(v) {
    if (!UID.test(v))
        throw badRequest('invalid_uid');
    return v;
}
export function buildApp(deps) {
    const app = Fastify({ logger: process.env.NODE_ENV !== 'test' });
    app.get('/health', async () => ({ status: 'ok' }));
    app.setErrorHandler((err, req, reply) => {
        if (err instanceof HttpError)
            return reply.status(err.status).send({ error: err.code });
        if (err.validation)
            return reply.status(400).send({ error: 'invalid_request' });
        req.log.error(err);
        return reply.status(500).send({ error: 'internal_error' });
    });
    if (!deps)
        return app;
    const rooms = new RoomService(deps.pool, deps.voice, (e) => app.log.error({ err: e }, 'voice sync failed'));
    // كل مسارات /v1 تتطلب Firebase ID Token صالحاً
    app.register(async (api) => {
        api.decorateRequest('uid', '');
        api.addHook('preHandler', async (req) => {
            const h = req.headers.authorization;
            if (!h?.startsWith('Bearer '))
                throw new HttpError(401, 'unauthenticated');
            try {
                req.uid = (await deps.verifier.verify(h.slice(7))).uid;
            }
            catch {
                throw new HttpError(401, 'unauthenticated');
            }
        });
        api.post('/rooms', async (req, reply) => {
            const b = (req.body ?? {});
            if (typeof b.title !== 'string')
                throw badRequest('invalid_title');
            if (b.topic !== undefined && b.topic !== null && typeof b.topic !== 'string')
                throw badRequest('invalid_topic');
            const room = await rooms.createRoom(req.uid, b.title, b.topic ?? null);
            return reply.status(201).send(room);
        });
        api.get('/rooms', async () => ({ rooms: await rooms.listOpenRooms() }));
        api.post('/rooms/:id/join', async (req) => rooms.join(req.uid, uuidParam(req.params.id)));
        api.post('/rooms/:id/close', async (req) => rooms.closeRoom(req.uid, uuidParam(req.params.id)));
        api.post('/rooms/:id/seat-requests', async (req, reply) => reply.status(201).send(await rooms.requestSeat(req.uid, uuidParam(req.params.id))));
        api.get('/rooms/:id/seat-requests', async (req) => ({
            requests: await rooms.listSeatRequests(req.uid, uuidParam(req.params.id)),
        }));
        api.post('/rooms/:id/seat-requests/:reqId/:decision', async (req) => {
            const { decision } = req.params;
            if (decision !== 'approve' && decision !== 'reject')
                throw badRequest('invalid_decision');
            return rooms.decideSeatRequest(req.uid, uuidParam(req.params.id), uuidParam(req.params.reqId), decision === 'approve');
        });
        api.post('/rooms/:id/seat/leave', async (req) => rooms.leaveSeat(req.uid, uuidParam(req.params.id)));
        api.post('/rooms/:id/members/:uid/mute', async (req) => rooms.mute(req.uid, uuidParam(req.params.id), uidParam(req.params.uid)));
        api.post('/rooms/:id/members/:uid/kick', async (req) => {
            const ban = (req.body ?? {}).ban === true;
            return rooms.kick(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), ban);
        });
        api.put('/rooms/:id/moderators/:uid', async (req, reply) => {
            await rooms.setModerator(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), true);
            return reply.status(204).send();
        });
        api.delete('/rooms/:id/moderators/:uid', async (req, reply) => {
            await rooms.setModerator(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), false);
            return reply.status(204).send();
        });
    }, { prefix: '/v1' });
    return app;
}
