import { NativeModule, requireOptionalNativeModule } from 'expo';
import type { PoseRecord } from '../../src/driver/protocol';

export type TrackingState = { active: boolean; message: string };
export type Capabilities = { supported: boolean; reason: string };
export type Recording = { uri: string; name: string };

declare class SurveyorTracking extends NativeModule<{
  onPose: (event: PoseRecord) => void;
  onState: (event: TrackingState) => void;
}> {
  capabilities(): Capabilities;
  start(beaconId: string, floorId: string): Promise<void>;
  stop(): Promise<void>;
  latestRecording(): Promise<Recording | null>;
}

export default requireOptionalNativeModule<SurveyorTracking>('SurveyorTracking');
