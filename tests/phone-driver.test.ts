import { describe, expect, test } from 'vitest';
import { PhoneSurveyDriver } from '../src/driver/phone-driver';
import { parseRecord } from '../src/driver/protocol';
const session = { type: 'session', version: 1, driver: 'phone-arkit',
  sessionId: 's1', frameId: 's1', floorId: 'first', beaconId: 'tag1', startedAt: 100,
  units: 'meters', axes: 'x-right,y-forward,z-up' };
const pose = { type: 'pose', version: 1, sessionId: 's1', frameId: 's1', sequence: 0,
  observedAt: 101, monotonicTime: 1, position: { x: 1, y: 2, z: 3 },
  heading: 0, tracking: 'normal', hasDepth: true };
const registration = { frameId: 's1', floorId: 'first', revision: 'r1', rotation: Math.PI / 2,
  translation: { x: 10, y: 20, z: 0 } };
const line = JSON.stringify;
function driver() { const d = new PhoneSurveyDriver(registration); d.consume(line(session)); return d; }
describe('walking driver', () => {
  test('registers meters and heading while retaining source timestamps and tag binding', () => {
    const p = driver().consume(line(pose))!;
    expect(p.position.x).toBeCloseTo(8); expect(p.position.y).toBeCloseTo(21);
    expect(p.position.z).toBe(3); expect(p.heading).toBeCloseTo(Math.PI / 2);
    expect(p.frameId).toBe('floor:first'); expect(p.sourceFrameId).toBe('s1');
    expect(p.observedAt).toBe(101); expect(p.beaconId).toBe('tag1');
  });
  test('rejects mixed frames, floors, sessions and out-of-order samples', () => {
    expect(() => new PhoneSurveyDriver(registration).consume(line({ ...session, floorId: 'other' }))).toThrow();
    expect(() => driver().consume(line({ ...pose, frameId: 'other' }))).toThrow();
    expect(() => driver().consume(line({ ...pose, sessionId: 's2', frameId: 's2' }))).toThrow();
    const d = driver(); d.consume(line(pose)); expect(() => d.consume(line(pose))).toThrow();
  });
  test('drops poor tracking and missing depth instead of calling them ground truth', () => {
    expect(driver().consume(line({ ...pose, tracking: 'limited' }))).toBeNull();
    expect(driver().consume(line({ ...pose, hasDepth: false }))).toBeNull();
  });
  test('requires an open session and valid finite fields', () => {
    expect(() => new PhoneSurveyDriver(registration).consume(line(pose))).toThrow();
    const d = driver(); d.consume(line({ type: 'end', version: 1, sessionId: 's1', endedAt: 102, reason: 'done' }));
    expect(() => d.consume(line(pose))).toThrow();
    expect(() => parseRecord(line({ ...pose, position: { x: null, y: 2, z: 3 } }))).toThrow();
    expect(() => parseRecord(line({ ...pose, version: 2 }))).toThrow();
  });
});
