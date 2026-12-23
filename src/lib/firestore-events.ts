export type TelemetryEventType =
  | 'connected'
  | 'trip:location'
  | 'geofence:approach_500m'
  | 'trip:state'
  | 'attendance:updated'
  | 'pin:validated'
  | 'incident:created'
  | 'incident:updated'
  | 'notification:created'
  | 'simulation:status';

export interface TelemetryEventMessage {
  type: TelemetryEventType;
  payload: Record<string, unknown>;
  timestamp: string;
}

type Listener = (event: TelemetryEventMessage) => void;
const listeners = new Set<Listener>();

export function subscribeTelemetryBus(listener: Listener): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function emitTelemetryEvent(type: TelemetryEventType, payload: Record<string, unknown>): void {
  const event: TelemetryEventMessage = {
    type,
    payload,
    timestamp: new Date().toISOString(),
  };
  listeners.forEach((fn) => {
    try {
      fn(event);
    } catch {
      // keep broadcasting to other listeners
    }
  });
}
