import { exportFirestoreReportCsv } from '@/lib/firestore-api';

export async function downloadServerCsv(params: {
  path: string;
  filename: string;
  query?: {
    from?: string;
    to?: string;
    schoolId?: number | string | null;
  };
  getAuthToken: () => Promise<string | null>;
}): Promise<void> {
  const { path, filename, query } = params;
  const csvText = await exportFirestoreReportCsv(path, query);
  const blob = new Blob([csvText], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  document.body.appendChild(anchor);
  anchor.click();
  document.body.removeChild(anchor);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
