export type SessionRecord = {
  type: 'session'; version: 1; driver: 'phone-arkit'; sessionId: string;
  frameId: string; beaconId: string; floorId: string; startedAt: number;
  units: 'meters'; axes: 'x-right,y-forward,z-up';
};
export type PoseRecord = {
  type: 'pose'; version: 1; sessionId: string; frameId: string; sequence: number;
  observedAt: number; monotonicTime: number;
  position: { x: number; y: number; z: number }; heading: number;
  tracking: 'normal' | 'limited' | 'unavailable'; hasDepth: boolean;
};
export type EndRecord = {
  type: 'end'; version: 1; sessionId: string; endedAt: number; reason: string;
};
export type SurveyRecord = SessionRecord | PoseRecord | EndRecord;

export function parseRecord(line: string): SurveyRecord {
  const r = JSON.parse(line);
  if (!r || r.version !== 1 || typeof r.sessionId !== 'string' || !r.sessionId) {
    throw new Error('Invalid Surveyor v1 record');
  }
  if (r.type === 'session' && r.driver === 'phone-arkit' &&
      r.frameId === r.sessionId && typeof r.beaconId === 'string' && r.beaconId.trim() &&
      typeof r.floorId === 'string' && r.floorId.trim() && Number.isFinite(r.startedAt) &&
      r.units === 'meters' && r.axes === 'x-right,y-forward,z-up') return r;
  if (r.type === 'pose' && r.frameId === r.sessionId &&
      Number.isSafeInteger(r.sequence) && r.sequence >= 0 &&
      [r.observedAt, r.monotonicTime, r.position?.x, r.position?.y,
        r.position?.z, r.heading].every(Number.isFinite) &&
      ['normal', 'limited', 'unavailable'].includes(r.tracking) &&
      typeof r.hasDepth === 'boolean') return r;
  if (r.type === 'end' && Number.isFinite(r.endedAt) && typeof r.reason === 'string') return r;
  throw new Error('Invalid Surveyor v1 record');
}
