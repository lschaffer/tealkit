import * as crypto from 'crypto';

const WS_GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

export interface WsFrame {
  fin: boolean;
  opcode: number;
  payload: Buffer;
}

export function computeWsAcceptKey(secWebSocketKey: string): string {
  return crypto
    .createHash('sha1')
    .update(secWebSocketKey.trim() + WS_GUID)
    .digest('base64');
}

export function encodeWsFrame(payload: Buffer | string, opcode: number = 0x1): Buffer {
  const data = typeof payload === 'string' ? Buffer.from(payload, 'utf8') : payload;
  const len = data.length;
  let header: Buffer;

  if (len < 126) {
    header = Buffer.alloc(2);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = len;
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = 127;
    header.writeUInt32BE(Math.floor(len / 0x100000000), 2);
    header.writeUInt32BE(len >>> 0, 6);
  }

  return Buffer.concat([header, data]);
}

export function decodeWsFrames(buffer: Buffer): { frames: WsFrame[]; remainder: Buffer } {
  const frames: WsFrame[] = [];
  let offset = 0;

  while (offset + 2 <= buffer.length) {
    const first = buffer[offset];
    const second = buffer[offset + 1];
    const fin = (first & 0x80) !== 0;
    const opcode = first & 0x0f;
    const masked = (second & 0x80) !== 0;
    let payloadLen = second & 0x7f;
    let headerLen = 2;

    if (payloadLen === 126) {
      if (offset + 4 > buffer.length) break;
      payloadLen = buffer.readUInt16BE(offset + 2);
      headerLen = 4;
    } else if (payloadLen === 127) {
      if (offset + 10 > buffer.length) break;
      const hi = buffer.readUInt32BE(offset + 2);
      const lo = buffer.readUInt32BE(offset + 6);
      payloadLen = hi * 0x100000000 + lo;
      headerLen = 10;
    }

    const maskLen = masked ? 4 : 0;
    const totalLen = headerLen + maskLen + payloadLen;
    if (offset + totalLen > buffer.length) break;

    const payload = Buffer.alloc(payloadLen);
    if (masked) {
      const maskOffset = offset + headerLen;
      const dataOffset = maskOffset + 4;
      for (let i = 0; i < payloadLen; i++) {
        payload[i] = buffer[dataOffset + i] ^ buffer[maskOffset + (i & 3)];
      }
    } else {
      buffer.copy(payload, 0, offset + headerLen, offset + totalLen);
    }

    frames.push({ fin, opcode, payload });
    offset += totalLen;
  }

  return {
    frames,
    remainder: offset > 0 ? buffer.subarray(offset) : buffer,
  };
}
