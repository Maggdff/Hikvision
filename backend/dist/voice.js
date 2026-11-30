import { AccessToken, RoomServiceClient } from 'livekit-server-sdk';
const TOKEN_TTL = '15m';
export class LiveKitProvider {
    url;
    apiKey;
    apiSecret;
    client;
    constructor(url, apiKey, apiSecret) {
        this.url = url;
        this.apiKey = apiKey;
        this.apiSecret = apiSecret;
        // RoomServiceClient يتوقع http(s)؛ العميل يتصل عبر wss
        this.client = new RoomServiceClient(url.replace(/^ws/, 'http'), apiKey, apiSecret);
    }
    get publicUrl() {
        return this.url;
    }
    async issueToken({ roomId, uid, canPublish }) {
        const at = new AccessToken(this.apiKey, this.apiSecret, { identity: uid, ttl: TOKEN_TTL });
        at.addGrant({
            roomJoin: true,
            room: roomId,
            canSubscribe: true,
            canPublish,
            canPublishSources: canPublish ? [2 /* MICROPHONE */] : [],
            canPublishData: false,
        });
        return at.toJwt();
    }
    async setCanPublish(roomId, uid, canPublish) {
        await this.client.updateParticipant(roomId, uid, {
            permission: {
                canSubscribe: true,
                canPublish,
                canPublishSources: canPublish ? [2] : [],
                canPublishData: false,
            },
        });
    }
    async muteParticipant(roomId, uid) {
        const p = await this.client.getParticipant(roomId, uid);
        for (const t of p.tracks) {
            if (!t.muted)
                await this.client.mutePublishedTrack(roomId, uid, t.sid, true);
        }
    }
    async removeParticipant(roomId, uid) {
        await this.client.removeParticipant(roomId, uid);
    }
    async closeRoom(roomId) {
        await this.client.deleteRoom(roomId);
    }
}
