import { useRef, useState } from 'react';
import { Camera, Trash2, UserRound } from 'lucide-react';

interface PhotoAvatarPickerProps {
  label: string;
  name?: string;
  value: string | null | undefined;
  onChange: (nextPhotoUrl: string) => void;
  size?: 'sm' | 'md' | 'lg';
  hint?: string;
}

const MAX_DATA_URL_LEN = 39500;

function getInitials(name?: string): string {
  const parts = (name ?? '').trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return '';
  if (parts.length === 1) return parts[0]!.slice(0, 2).toUpperCase();
  return `${parts[0]![0] ?? ''}${parts[parts.length - 1]![0] ?? ''}`.toUpperCase();
}

async function compressImageToDataUrl(file: File): Promise<string> {
  const dataUrl = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result ?? ''));
    reader.onerror = () => reject(new Error('Falha ao ler a imagem.'));
    reader.readAsDataURL(file);
  });

  const img = await new Promise<HTMLImageElement>((resolve, reject) => {
    const el = new Image();
    el.onload = () => resolve(el);
    el.onerror = () => reject(new Error('Ficheiro de imagem inválido.'));
    el.src = dataUrl;
  });

  const canvas = document.createElement('canvas');
  const targetSize = 160;
  canvas.width = targetSize;
  canvas.height = targetSize;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Não foi possível processar a imagem.');

  // Center-crop square
  const side = Math.min(img.width, img.height);
  const sx = (img.width - side) / 2;
  const sy = (img.height - side) / 2;
  ctx.drawImage(img, sx, sy, side, side, 0, 0, targetSize, targetSize);

  for (const quality of [0.78, 0.65, 0.52, 0.4, 0.28]) {
    const out = canvas.toDataURL('image/jpeg', quality);
    if (out.length <= MAX_DATA_URL_LEN) return out;
  }

  // Smaller fallback if photo is unusually detailed
  const small = document.createElement('canvas');
  small.width = 128;
  small.height = 128;
  const sCtx = small.getContext('2d');
  if (!sCtx) throw new Error('Não foi possível redimensionar a imagem.');
  sCtx.drawImage(img, sx, sy, side, side, 0, 0, 128, 128);
  const fallback = small.toDataURL('image/jpeg', 0.6);
  if (fallback.length <= MAX_DATA_URL_LEN) return fallback;

  return small.toDataURL('image/jpeg', 0.35);
}

export function PhotoAvatarPicker({
  label,
  name,
  value,
  onChange,
  size = 'md',
  hint = 'JPG, PNG ou WEBP · Guardada automaticamente no perfil',
}: PhotoAvatarPickerProps) {
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const dims =
    size === 'sm' ? 'w-11 h-11 text-xs' : size === 'lg' ? 'w-16 h-16 text-base' : 'w-14 h-14 text-sm';
  const trimmed = (value ?? '').trim();
  const initials = getInitials(name);

  async function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    if (!file.type.startsWith('image/')) {
      setError('Selecione um ficheiro de imagem válido.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      const compressed = await compressImageToDataUrl(file);
      onChange(compressed);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Erro ao carregar foto.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="flex items-center gap-3 rounded-xl bg-slide-bg border border-white/10 p-3">
      <div className="relative shrink-0">
        <button
          type="button"
          onClick={() => inputRef.current?.click()}
          disabled={busy}
          className={`${dims} rounded-full overflow-hidden border-2 border-white/20 bg-slide-surface grid place-items-center text-white font-black cursor-pointer hover:border-[#e11d2e] transition`}
          title={trimmed ? 'Alterar foto' : 'Adicionar foto'}
        >
          {trimmed ? (
            <img src={trimmed} alt={name || label} className="w-full h-full object-cover" />
          ) : initials ? (
            <span>{initials}</span>
          ) : (
            <UserRound className="w-5 h-5 text-slide-dim" />
          )}
        </button>
        <button
          type="button"
          onClick={() => inputRef.current?.click()}
          disabled={busy}
          aria-label="Escolher foto"
          className="absolute -bottom-0.5 -right-0.5 w-6 h-6 rounded-full bg-[#e11d2e] text-white grid place-items-center shadow border-2 border-slide-bg cursor-pointer hover:bg-[#c81020] transition"
        >
          <Camera className="w-3 h-3" />
        </button>
      </div>

      <div className="flex-1 min-w-0">
        <div className="text-[11px] font-bold text-white truncate">{label}</div>
        <div className="text-[10px] text-slide-dim leading-snug">{busy ? 'A otimizar imagem...' : hint}</div>
        {error && <div className="text-[10px] text-red-400 mt-0.5 font-semibold">{error}</div>}
        <div className="flex items-center gap-2 mt-1.5">
          <button
            type="button"
            disabled={busy}
            onClick={() => inputRef.current?.click()}
            className="px-2.5 py-1 rounded-lg bg-white text-zinc-950 font-bold text-[10px] hover:bg-zinc-200 cursor-pointer disabled:opacity-50"
          >
            {trimmed ? 'Alterar Foto' : 'Carregar Foto'}
          </button>
          {trimmed && (
            <button
              type="button"
              disabled={busy}
              onClick={() => onChange('')}
              className="px-2 py-1 rounded-lg bg-slide-surface text-red-400 font-bold text-[10px] inline-flex items-center gap-1 hover:bg-white/10 cursor-pointer disabled:opacity-50"
            >
              <Trash2 className="w-3 h-3" />
              Remover
            </button>
          )}
        </div>
      </div>

      <input
        ref={inputRef}
        type="file"
        accept="image/*"
        onChange={handleFileChange}
        className="hidden"
      />
    </div>
  );
}
