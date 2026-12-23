import { useEffect, type ButtonHTMLAttributes, type InputHTMLAttributes, type ReactNode } from "react";
import { Loader2, X } from "lucide-react";
import { cn } from "../utils/cn";
import { hue, initials } from "../lib/util";

export function Avatar({ name, seed, size = 44, online, ring, className }: { name?: string; seed?: string; size?: number; online?: boolean; ring?: "new" | "seen" | false; className?: string }) {
  const h = hue(seed || name || "?");
  return (
    <div className={cn("relative shrink-0", className)} style={{ width: size, height: size }}>
      <div
        className={cn("w-full h-full rounded-full flex items-center justify-center font-semibold text-white select-none", ring === "new" && "ring-2 ring-accent ring-offset-2 ring-offset-bg", ring === "seen" && "ring-2 ring-line ring-offset-2 ring-offset-bg")}
        style={{ background: `linear-gradient(135deg, hsl(${h} 70% 55%), hsl(${(h + 40) % 360} 70% 40%))`, fontSize: size * 0.38 }}
      >
        {initials(name)}
      </div>
      {online && <span className="absolute bottom-0 right-0 w-3 h-3 rounded-full bg-emerald-400 border-2 border-panel" />}
    </div>
  );
}

export function Spinner({ className }: { className?: string }) {
  return <Loader2 className={cn("animate-spin", className)} size={18} />;
}

export function Btn({ variant = "primary", loading, className, children, ...p }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: "primary" | "ghost" | "danger" | "soft"; loading?: boolean }) {
  const v = {
    primary: "bg-accent text-accent-fg hover:brightness-110 shadow-lg shadow-accent/20",
    soft: "bg-panel2 text-ink hover:brightness-125 border border-line",
    ghost: "text-muted hover:text-ink hover:bg-panel2",
    danger: "bg-red-500/90 text-white hover:bg-red-500",
  }[variant];
  return (
    <button
      {...p}
      disabled={p.disabled || loading}
      className={cn("inline-flex items-center justify-center gap-2 rounded-2xl px-4 py-2.5 text-sm font-semibold transition active:scale-[.97] disabled:opacity-50 disabled:cursor-not-allowed", v, className)}
    >
      {loading && <Spinner />}
      {children}
    </button>
  );
}

export function Input({ label, hint, error, className, ...p }: InputHTMLAttributes<HTMLInputElement> & { label?: string; hint?: string; error?: string | null }) {
  return (
    <label className="block">
      {label && <span className="block text-xs font-medium text-muted mb-1.5">{label}</span>}
      <input
        {...p}
        className={cn("w-full rounded-2xl bg-panel2 border border-line px-4 py-3 text-sm text-ink placeholder:text-muted/70 outline-none focus:border-accent focus:ring-2 focus:ring-accent/25 transition", error && "border-red-500/60", className)}
      />
      {error ? <span className="block text-xs text-red-400 mt-1.5">{error}</span> : hint ? <span className="block text-xs text-muted mt-1.5">{hint}</span> : null}
    </label>
  );
}

export function Toggle({ checked, onChange, disabled }: { checked: boolean; onChange: (v: boolean) => void; disabled?: boolean }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      disabled={disabled}
      onClick={() => onChange(!checked)}
      className={cn("relative w-11 h-6 rounded-full transition shrink-0 disabled:opacity-50", checked ? "bg-accent" : "bg-line")}
    >
      <span className={cn("absolute top-0.5 left-0.5 w-5 h-5 rounded-full bg-white transition-transform", checked && "translate-x-5")} />
    </button>
  );
}

export function Sheet({ title, onClose, children, wide }: { title: string; onClose: () => void; children: ReactNode; wide?: boolean }) {
  useEffect(() => {
    const f = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", f);
    return () => window.removeEventListener("keydown", f);
  }, [onClose]);
  return (
    <div className="fixed inset-0 z-50 flex items-end md:items-center justify-center bg-black/60 backdrop-blur-sm" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className={cn("anim-sheet bg-panel border border-line w-full max-h-[88vh] overflow-y-auto rounded-t-3xl md:rounded-3xl p-5 shadow-2xl", wide ? "md:max-w-xl" : "md:max-w-md")}>
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-lg font-bold">{title}</h2>
          <button onClick={onClose} className="p-2 -mr-2 rounded-full text-muted hover:text-ink hover:bg-panel2" aria-label="Close">
            <X size={18} />
          </button>
        </div>
        {children}
      </div>
    </div>
  );
}

export function Empty({ icon, title, text, action }: { icon: ReactNode; title: string; text?: string; action?: ReactNode }) {
  return (
    <div className="anim-fade-up flex flex-col items-center justify-center text-center px-8 py-14 gap-3">
      <div className="w-16 h-16 rounded-3xl bg-accent/15 text-accent flex items-center justify-center">{icon}</div>
      <h3 className="font-semibold text-base">{title}</h3>
      {text && <p className="text-sm text-muted max-w-xs">{text}</p>}
      {action}
    </div>
  );
}

export function ListSkeleton({ rows = 6 }: { rows?: number }) {
  return (
    <div className="px-3 space-y-3 py-2">
      {Array.from({ length: rows }).map((_, i) => (
        <div key={i} className="flex items-center gap-3">
          <div className="skeleton w-11 h-11 rounded-full" />
          <div className="flex-1 space-y-2">
            <div className="skeleton h-3 rounded w-1/3" />
            <div className="skeleton h-3 rounded w-3/4" />
          </div>
        </div>
      ))}
    </div>
  );
}

export function ErrorBox({ msg, onRetry }: { msg: string; onRetry?: () => void }) {
  return (
    <div className="m-4 p-4 rounded-2xl bg-red-500/10 border border-red-500/30 text-sm text-red-300 space-y-3">
      <p>{msg}</p>
      {onRetry && <Btn variant="soft" onClick={onRetry}>Retry</Btn>}
    </div>
  );
}

export function Row({ icon, title, sub, right, onClick, danger }: { icon?: ReactNode; title: string; sub?: string; right?: ReactNode; onClick?: () => void; danger?: boolean }) {
  const Tag = onClick ? "button" : "div";
  return (
    <Tag onClick={onClick} className={cn("w-full flex items-center gap-3 px-4 py-3.5 text-left", onClick && "hover:bg-panel2 transition", danger && "text-red-400")}>
      {icon && <span className={cn("w-9 h-9 rounded-xl flex items-center justify-center shrink-0", danger ? "bg-red-500/15" : "bg-accent/15 text-accent")}>{icon}</span>}
      <span className="flex-1 min-w-0">
        <span className="block text-sm font-medium">{title}</span>
        {sub && <span className="block text-xs text-muted mt-0.5">{sub}</span>}
      </span>
      {right}
    </Tag>
  );
}
