import { doc, getDoc } from 'firebase/firestore';
import { db } from '@/lib/firebase';

export async function downloadInvoicePdf(params: {
  invoiceId: number;
  invoiceNumber?: string;
  isPaid?: boolean;
  getAuthToken: () => Promise<string | null>;
}): Promise<void> {
  const { invoiceId, invoiceNumber, isPaid } = params;
  const snap = await getDoc(doc(db, 'invoices', String(invoiceId)));
  const data = snap.exists() ? snap.data() : {};
  const label = isPaid ? 'RECIBO DE PAGAMENTO' : 'FATURA PRÓ-FORMA';
  const safeInvoice = (invoiceNumber || String(data.invoiceNumber || invoiceId)).replace(/[^a-zA-Z0-9._-]+/g, '_');

  const lines = [
    'MôBus Angola Transporte Escolar Lda.',
    'NIF: 5417209418 · Luanda, Angola',
    '========================================',
    `${label}: ${safeInvoice}`,
    `Aluno: ${String(data.studentName ?? '—')}`,
    `Encarregado: ${String(data.guardianName ?? '—')}`,
    `Descrição: ${String(data.description ?? 'Transporte escolar')}`,
    `Valor (AOA): ${Number(data.amountAoa ?? 0).toLocaleString('pt-AO')} Kz`,
    `IVA: ${Number(data.ivaPercent ?? 14)}%`,
    `Entidade Multicaixa: ${String(data.paymentEntity ?? '00845')}`,
    `Referência: ${String(data.paymentReferencePin ?? '—')}`,
    `Estado: ${String(data.status ?? (isPaid ? 'confirmed' : 'pending_provider'))}`,
    '========================================',
    `Gerado via Firebase em ${new Date().toLocaleString('pt-AO')}`,
  ];

  const blob = new Blob([lines.join('\n')], { type: 'text/plain;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = `${isPaid ? 'Recibo_MoBus' : 'Fatura_Proforma_MoBus'}_${safeInvoice}.txt`;
  document.body.appendChild(anchor);
  anchor.click();
  document.body.removeChild(anchor);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
