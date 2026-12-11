'use dom';

import { useState } from 'react';
import { Button } from '@ui-sdk/react/button';
import { Field, FieldLabel, FieldDescription } from '@ui-sdk/react/field';
import { Input } from '@ui-sdk/react/input';
import type { PoseRecord } from '../driver/protocol';
import './styles.css';

type Props = {
  supported: boolean; active: boolean; message: string; count: number;
  pose: PoseRecord | null;
  onStart: (beaconId: string, floorId: string) => Promise<void>;
  onStop: () => Promise<void>;
  onExport: () => Promise<void>;
  dom?: import('expo/dom').DOMProps;
};

export default function SurveyScreen(props: Props) {
  const [beaconId, setBeaconId] = useState('');
  const [floorId, setFloorId] = useState('');
  return (
    <main>
      <header><p className="eyebrow">ESPresense · Walking driver</p>
        <h1>Survey your space.</h1>
        <p>Walk with your BLE tag while your phone maps its position.</p></header>
      <section aria-label="Survey setup">
        <Field name="beacon"><FieldLabel>BLE tag ID</FieldLabel>
          <Input defaultValue="" onValueChange={setBeaconId} disabled={props.active}
            autoCapitalize="none" autoCorrect="off" placeholder="Your ESPresense beacon ID" />
          <FieldDescription>Carry an external tag close to the phone. The phone does not advertise a beacon.</FieldDescription>
        </Field>
        <Field name="floor"><FieldLabel>Floor ID</FieldLabel>
          <Input defaultValue="" onValueChange={setFloorId} disabled={props.active}
            autoCapitalize="none" placeholder="Your Companion floor ID" />
        </Field>
      </section>
      <section className="readout" aria-label="Tracking status">
        <p role="status">{props.message}</p>
        <dl><div><dt>Samples saved</dt><dd>{props.count}</dd></div>
          <div><dt>Tracking</dt><dd>{props.pose?.tracking ?? 'Not started'}</dd></div>
          <div><dt>LiDAR depth</dt><dd>{props.pose?.hasDepth ? 'Available' : 'Waiting'}</dd></div></dl>
        {props.pose && <p>Position: {props.pose.position.x.toFixed(2)}, {props.pose.position.y.toFixed(2)}, {props.pose.position.z.toFixed(2)} m</p>}
      </section>
      <div className="actions">
        <Button disabled={!props.supported || props.active || !beaconId.trim() || !floorId.trim()}
          onClick={() => props.onStart(beaconId.trim(), floorId.trim())}>Start walking survey</Button>
        <Button disabled={!props.active} onClick={props.onStop}>Finish survey</Button>
        <Button disabled={props.active} onClick={props.onExport}>Export latest recording</Button>
      </div>
      <footer>Keep the app open and the camera facing the room. Each survey needs alignment to your floor plan. Recordings stay on this device until you share them.</footer>
    </main>
  );
}
