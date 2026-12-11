import { parseRecord, type PoseRecord, type SessionRecord } from './protocol';

export type Registration = {
  frameId: string; floorId: string; revision: string;
  rotation: number; translation: { x: number; y: number; z: number };
};
export type RegisteredPose = PoseRecord & {
  sourceFrameId: string;
  beaconId: string; floorId: string; registrationRevision: string;
};

export class PhoneSurveyDriver {
  readonly capabilities = { pose: true, navigation: false, dock: false } as const;
  private session?: SessionRecord;
  private ended = false;
  private sequence = -1;
  private monotonic = -Infinity;

  constructor(private readonly registration: Registration) {
    if (!registration.revision || !registration.frameId || !registration.floorId ||
      ![registration.rotation, ...Object.values(registration.translation)].every(Number.isFinite)) {
      throw new Error('A finite, versioned map registration is required');
    }
  }

  consume(line: string): RegisteredPose | null {
    const r = parseRecord(line);
    if (r.type === 'session') {
      if (this.session) throw new Error('Use a new driver for each recording');
      if (r.frameId !== this.registration.frameId || r.floorId !== this.registration.floorId) {
        throw new Error('Registration does not match this session and floor');
      }
      this.session = r;
      return null;
    }
    if (!this.session || r.sessionId !== this.session.sessionId || this.ended) {
      throw new Error('Missing, ended, or mismatched session');
    }
    if (r.type === 'end') { this.ended = true; return null; }
    if (r.sequence <= this.sequence || r.monotonicTime <= this.monotonic) {
      throw new Error('Out-of-order pose');
    }
    this.sequence = r.sequence;
    this.monotonic = r.monotonicTime;
    if (r.tracking !== 'normal' || !r.hasDepth) return null;
    const { rotation, translation } = this.registration;
    const c = Math.cos(rotation), s = Math.sin(rotation);
    return { ...r, sourceFrameId: r.frameId, frameId: `floor:${this.session.floorId}`, position: {
      x: c * r.position.x - s * r.position.y + translation.x,
      y: s * r.position.x + c * r.position.y + translation.y,
      z: r.position.z + translation.z,
    }, heading: Math.atan2(Math.sin(r.heading + rotation), Math.cos(r.heading + rotation)),
    beaconId: this.session.beaconId, floorId: this.session.floorId,
    registrationRevision: this.registration.revision };
  }
}
