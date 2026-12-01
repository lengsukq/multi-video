import { createPrivateKey, randomUUID, sign } from 'node:crypto';

/** IVS self-signed ES384 tokens use a stable jti across exchanges. */
export function createIvsTokenSigner(publicKeyArn: string, privateKeyPem: string) {
  const key = createPrivateKey(privateKeyPem.replace(/\\n/g, '\n'));
  if (key.asymmetricKeyType !== 'ec' || key.asymmetricKeyDetails?.namedCurve !== 'secp384r1') {
    throw new Error('IVS signing requires a P-384 EC private key.');
  }
  if (!/^arn:[^:]+:ivs:[^:]+:\d{12}:public-key\/.+$/.test(publicKeyArn)) {
    throw new Error('Invalid IVS public key ARN.');
  }
  const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url');
  return (input: {
    stageArn: string; endpoints: { events: string; whip: string };
    userId: string; displayName: string; role: string;
    durationMinutes: number; capabilities: string[]; participantId?: string;
  }) => {
    if (input.stageArn.split(':').slice(0, 5).join(':') !== publicKeyArn.split(':').slice(0, 5).join(':')) {
      throw new Error('IVS signing key must belong to the stage account and region.');
    }
    const participantId = input.participantId ?? randomUUID();
    const iat = Math.floor(Date.now() / 1000);
    const exp = iat + input.durationMinutes * 60;
    const header = encode({ alg: 'ES384', typ: 'JWT', kid: publicKeyArn });
    const payload = encode({
      exp, iat, jti: participantId, user_id: input.userId,
      resource: input.stageArn, topic: input.stageArn.split('/').at(-1),
      events_url: input.endpoints.events, whip_url: input.endpoints.whip,
      capabilities: {
        allow_publish: input.capabilities.includes('PUBLISH'),
        allow_subscribe: input.capabilities.includes('SUBSCRIBE'),
      },
      attributes: {
        displayName: input.displayName, role: input.role,
        isFeatured: input.role === 'host' && !input.userId.endsWith('#content') ? 'true' : 'false',
      },
      version: '1.0',
    });
    const unsigned = `${header}.${payload}`;
    const signature = sign('sha384', Buffer.from(unsigned), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
    return { token: `${unsigned}.${signature}`, participantId, capabilities: input.capabilities,
      expiresAtMs: exp * 1000 };
  };
}
