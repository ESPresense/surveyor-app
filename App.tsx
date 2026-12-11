import { useEffect, useState } from 'react';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import * as Sharing from 'expo-sharing';
import Tracking from './modules/surveyor-tracking';
import type { PoseRecord } from './src/driver/protocol';
import SurveyScreen from './src/ui/SurveyScreen';

export default function App() {
  const [active, setActive] = useState(false);
  const [count, setCount] = useState(0);
  const [pose, setPose] = useState<PoseRecord | null>(null);
  const capabilities = Tracking?.capabilities();
  const [message, setMessage] = useState(capabilities?.reason ??
    'Install an iOS development build on a LiDAR-equipped device to record. Web and Expo Go cannot capture LiDAR.');

  useEffect(() => {
    if (!Tracking) return;
    const poses = Tracking.addListener('onPose', (event) => {
      setPose(event); setCount(event.sequence + 1);
    });
    const state = Tracking.addListener('onState', (event) => {
      setActive(event.active); setMessage(event.message);
    });
    return () => {
      poses.remove();
      state.remove();
      void Tracking?.stop().catch((error: unknown) => {
        console.warn('Could not finalize survey during cleanup:', error);
      });
    };
  }, []);

  async function perform(action: () => Promise<void>) {
    try { await action(); } catch (error) {
      setMessage(error instanceof Error ? error.message : 'The action could not be completed.');
    }
  }

  return <SafeAreaProvider><SafeAreaView style={{ flex: 1, backgroundColor: '#f5f3ed' }}>
    <SurveyScreen dom={{ scrollEnabled: true }} active={active}
      supported={capabilities?.supported ?? false} message={message} count={count} pose={pose}
      onStart={async (beaconId, floorId) => perform(async () => {
        if (!Tracking) throw new Error('The native LiDAR module is unavailable.');
        await Tracking.start(beaconId, floorId); setCount(0); setPose(null);
      })}
      onStop={async () => perform(async () => { await Tracking?.stop(); })}
      onExport={async () => perform(async () => {
        const recording = await Tracking?.latestRecording();
        if (!recording) throw new Error('Record a walking survey before exporting.');
        if (!await Sharing.isAvailableAsync()) throw new Error('File sharing is unavailable on this device.');
        await Sharing.shareAsync(recording.uri, { mimeType: 'application/x-ndjson',
          UTI: 'public.plain-text', dialogTitle: 'Export walking survey' });
      })}
    />
  </SafeAreaView></SafeAreaProvider>;
}
