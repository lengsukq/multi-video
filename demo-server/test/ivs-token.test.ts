import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import test from 'node:test';
import { createIvsTokenSigner } from '../ivs-token.ts';

test('IVS ES384 exchange preserves immutable fields and changes publish rights', () => {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'secp384r1' });
  const kid = 'arn:aws:ivs:us-west-2:123456789012:public-key/test';
  const signer = createIvsTokenSigner(kid, privateKey.export({type: 'pkcs8', format: 'pem'}).toString());
  const initial = {
    stageArn: 'arn:aws:ivs:us-west-2:123456789012:stage/test',
    endpoints: { events: 'wss://global.events.live-video.net', whip: 'https://example.whip.live-video.net' },
    userId: 'viewer-1', displayName: 'Viewer', role: 'viewer', durationMinutes: 60,
    capabilities: ['SUBSCRIBE'],
  };
  const viewer = signer(initial);
  const publisher = signer({...initial, participantId: viewer.participantId, role: 'participant',
    capabilities: ['PUBLISH', 'SUBSCRIBE']});
  function decode(token: string) {
    const [header, payload, signature] = token.split('.');
    assert.deepEqual(JSON.parse(Buffer.from(header!, 'base64url').toString()), {alg: 'ES384', typ: 'JWT', kid});
    const rawSignature = Buffer.from(signature!, 'base64url');
    assert.equal(rawSignature.length, 96);
    assert.ok(verify('sha384', Buffer.from(`${header}.${payload}`), {key: publicKey, dsaEncoding: 'ieee-p1363'}, rawSignature));
    return JSON.parse(Buffer.from(payload!, 'base64url').toString());
  }
  const before = decode(viewer.token);
  const after = decode(publisher.token);
  for (const field of ['jti', 'resource', 'topic', 'events_url', 'whip_url']) {
    assert.equal(before[field], after[field]);
  }
  assert.equal(before.capabilities.allow_publish, false);
  assert.equal(after.capabilities.allow_publish, true);
  assert.equal(after.capabilities.allow_subscribe, true);
});
