import React from 'react';
import { act, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createAgent } from '@ui-sdk/react/agent';
import { expect, test, vi } from 'vitest';
import SurveyScreen from '../src/ui/SurveyScreen';
const agent = createAgent();
const props = { supported: true, active: false, message: 'Ready', count: 0, pose: null,
  onStart: vi.fn(async () => {}), onStop: vi.fn(async () => {}), onExport: vi.fn(async () => {}) };

test('agent discovers every control and fills the survey bindings', async () => {
  render(<SurveyScreen {...props} />);
  const entries = agent.snapshot().filter(e => !e.offPage && e.component !== 'more');
  for (const entry of entries) expect(entry.label).toBeTruthy();
  const labels = entries.map(e => e.label);
  for (const label of ['BLE tag ID', 'Floor ID', 'Start walking survey', 'Finish survey', 'Export latest recording']) {
    expect(labels).toContain(label);
  }
  await act(async () => {
    const result = await agent.act({ steps: [
      { ref: 'BLE tag ID', action: 'setValue', args: ['tag1'] },
      { ref: 'Floor ID', action: 'setValue', args: ['first'] },
    ] });
    expect(result.ok, result.error?.message).toBe(true);
  });
  expect((screen.getByLabelText('BLE tag ID') as HTMLInputElement).value).toBe('tag1');
  expect((screen.getByLabelText('Floor ID') as HTMLInputElement).value).toBe('first');
});

test('keyboard starts a bound survey and buttons finish and export', async () => {
  const user = userEvent.setup();
  const view = render(<SurveyScreen {...props} />);
  const start = screen.getByRole('button', { name: 'Start walking survey' });
  expect(start.getAttribute('data-disabled')).not.toBeNull();
  await user.type(screen.getByLabelText('BLE tag ID'), 'tag1');
  await user.type(screen.getByLabelText('Floor ID'), 'first');
  start.focus(); await user.keyboard('{Enter}');
  expect(props.onStart).toHaveBeenCalledWith('tag1', 'first');
  view.rerender(<SurveyScreen {...props} active />);
  await user.click(screen.getByRole('button', { name: 'Finish survey' }));
  expect(props.onStop).toHaveBeenCalled();
  view.rerender(<SurveyScreen {...props} />);
  await user.click(screen.getByRole('button', { name: 'Export latest recording' }));
  expect(props.onExport).toHaveBeenCalled();
});

test('unsupported hardware cannot start recording', () => {
  render(<SurveyScreen {...props} supported={false} />);
  expect(screen.getByRole('button', { name: 'Start walking survey' }).getAttribute('data-disabled')).not.toBeNull();
});
