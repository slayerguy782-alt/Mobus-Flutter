import { useEffect, useRef, useState } from 'react';
import { collection, limit, onSnapshot, query } from 'firebase/firestore';
import { useAuth } from '@/contexts/AuthContext';
import { db } from '@/lib/firebase';
import { subscribeTelemetryBus, type TelemetryEventMessage } from '@/lib/firestore-events';

export type TelemetryEvent = TelemetryEventMessage;

export function useTelemetrySocket(onEvent?: (event: TelemetryEvent) => void) {
  const { isAuthenticated } = useAuth();
  const [connected, setConnected] = useState(false);
  const [recentEvents, setRecentEvents] = useState<TelemetryEvent[]>([]);
  const [lastEvent, setLastEvent] = useState<TelemetryEvent | null>(null);
  const onEventRef = useRef(onEvent);
  onEventRef.current = onEvent;

  useEffect(() => {
    if (!isAuthenticated) {
      setConnected(false);
      return;
    }

    setConnected(true);
    const unsubscribeBus = subscribeTelemetryBus((event) => {
      setLastEvent(event);
      if (event.type !== 'connected') {
        setRecentEvents((prev) => [event, ...prev].slice(0, 25));
      }
      onEventRef.current?.(event);
    });

    const tripsQuery = query(collection(db, 'trips'), limit(20));
    const unsubscribeTrips = onSnapshot(
      tripsQuery,
      (snapshot) => {
        snapshot.docChanges().forEach((change) => {
          if (change.type === 'modified') {
            const data = change.doc.data();
            const ev: TelemetryEvent = {
              type: 'trip:location',
              payload: {
                tripId: Number(data.id),
                routeCode: data.routeCode,
                lat: data.lastLat ? Number(data.lastLat) : undefined,
                lng: data.lastLng ? Number(data.lastLng) : undefined,
                gpsStatus: data.gpsStatus,
                state: data.state,
                progressT: data.progressT,
              },
              timestamp: new Date().toISOString(),
            };
            setLastEvent(ev);
            setRecentEvents((prev) => [ev, ...prev].slice(0, 25));
            onEventRef.current?.(ev);
          }
        });
      },
      () => {
        setConnected(false);
      }
    );

    return () => {
      unsubscribeBus();
      unsubscribeTrips();
      setConnected(false);
    };
  }, [isAuthenticated]);

  return { connected, lastEvent, recentEvents };
}
