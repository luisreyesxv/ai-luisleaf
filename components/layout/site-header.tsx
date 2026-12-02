import LogoButton from "./logo-button";

export function SiteHeader() {
  return (
    <header className="relative z-10 mx-auto flex w-full max-w-7xl items-center justify-between px-6 py-6 sm:px-10 gap-4">
      <LogoButton />
      <span className="rounded-full border border-border bg-surface px-4 py-2 text-xs font-bold uppercase tracking-[0.15em] text-muted">
        A party game for everyone
      </span>
    </header>
  );
}
