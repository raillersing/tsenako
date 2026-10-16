'use client';
import { useEffect, useRef, useState } from 'react';
import { normalizeBarcode } from '@/domain/barcode';

export default function ScanPage() {
  const [value, setValue] = useState('');
  const [msg, setMsg] = useState('');
  const videoRef = useRef<HTMLVideoElement>(null);

  useEffect(() => {
    (async () => {
      try {
        const { BrowserMultiFormatReader } = await import('@zxing/browser');
        const reader = new BrowserMultiFormatReader();
        const devices = await BrowserMultiFormatReader.listVideoInputDevices();
        if (devices[0] && videoRef.current) {
          await reader.decodeFromVideoDevice(devices[0].deviceId, videoRef.current, (res) => {
            if (res) {
              const raw = normalizeBarcode(res.getText());
              setValue(raw);
              setMsg(`Scanné : ${raw}`);
            }
          });
        }
      } catch {
        setMsg('Caméra indisponible — utilisez la douchette clavier.');
      }
    })();
  }, []);

  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Scanner</h1>
      <video ref={videoRef} className="w-full border rounded mt-2" />
      <input value={value} onChange={(e) => setValue(e.target.value)} placeholder="Code (douchette = clavier)" autoFocus className="border rounded p-2 w-full mt-2" />
      <p className="text-xs mt-1">{msg}</p>
      <button onClick={() => (location.href = `/stock?barcode=${encodeURIComponent(value)}`)} className="bg-primary text-white rounded p-2 w-full mt-2">Rechercher produit</button>
    </main>
  );
}
