import { useEffect, useState } from "react";

function read(): string[] {
  const h = window.location.hash.replace(/^#\/?/, "");
  return h.split("/").filter(Boolean);
}

export function useRoute(): string[] {
  const [r, setR] = useState<string[]>(read);
  useEffect(() => {
    const f = () => setR(read());
    window.addEventListener("hashchange", f);
    return () => window.removeEventListener("hashchange", f);
  }, []);
  return r;
}

export function go(path: string) {
  window.location.hash = "/" + path.replace(/^\/+/, "");
}

export function back(fallback: string) {
  if (window.history.length > 1) window.history.back();
  else go(fallback);
}
