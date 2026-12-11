"use client";

import { useEffect, useState, type CSSProperties, type ReactNode } from "react";
import { shuffle } from "fast-shuffle";

import { DrawnCard } from "@/components/drawably/drawn-card";

type HecklePostItsProps = {
  variant?: "shared" | "mini";
};

type Heckle = {
  caption: string;
  artwork: ReactNode;
  rotation: number;
  offsetY: number;
};

const STICKY_NOTE_COLORS = [
  "#F8DF79",
  "#F6B8B0",
  "#BFE3C0",
  "#D6C8F0",
  "#B9DDF0",
  "#F5C49B",
  "#D8E88C",
];

const SAMPLE_HECKLES: Heckle[] = [
  {
    caption: "That's a clue, not a TED Talk.",
    artwork: <span className="text-6xl">💥</span>,
    rotation: -5,
    offsetY: 10,
  },
  {
    caption: "Stop acting like the Wi-Fi is lagging!",
    artwork: <span className="text-6xl">🤡</span>,
    rotation: 4,
    offsetY: -12,
  },
  {
    caption: "Less thinking, more blinking!",
    artwork: <span className="text-6xl">👀</span>,
    rotation: -2,
    offsetY: 6,
  },
];

export function HecklePostIts({ variant = "shared" }: HecklePostItsProps) {
  const isMini = variant === "mini";
  const heckles = isMini ? SAMPLE_HECKLES.slice(0, 1) : SAMPLE_HECKLES;
  const [colors, setColors] = useState(STICKY_NOTE_COLORS);

  // Shuffle after hydration so server and client initially render the same colors.
  useEffect(() => {
    const frame = window.requestAnimationFrame(() => {
      setColors(shuffle(STICKY_NOTE_COLORS));
    });

    return () => window.cancelAnimationFrame(frame);
  }, []);

  return (
    <section
      aria-label="Heckle notes"
      className={
        isMini
          ? "flex items-start justify-end"
          : "mx-auto w-full max-w-3xl overflow-visible py-5"
      }
    >
      <div
        className={
          isMini ? "flex max-w-full" : "flex items-center justify-center px-5"
        }
      >
        {heckles.map((heckle, index) => (
          <div
            key={`${variant}-${index}`}
            className={[
              "heckle-post-it relative shrink-0",
              isMini ? "w-28" : "w-[min(34vw,190px)] first:ml-0 -ml-6 sm:-ml-8",
            ].join(" ")}
            style={
              {
                "--note-rotation": `${heckle.rotation}deg`,
                "--note-offset-y": `${heckle.offsetY}px`,
                backgroundColor: colors[index % colors.length],
                boxShadow: "6px 9px 0 rgba(37, 34, 30, 0.24)",
                animationDelay: `${index * 140}ms`,
                zIndex: index + 1,
              } as CSSProperties
            }
          >
            <DrawnCard stroke="#25221E" className="h-full bg-transparent p-2">
              <div
                className="flex aspect-square items-center justify-center overflow-hidden"
                style={{ backgroundColor: "rgba(255,255,255,0.16)" }}
              >
                {heckle.artwork}
              </div>

              <p
                className={
                  isMini
                    ? "px-1 pt-2 pb-1 text-center text-[10px] leading-tight font-black text-[#25221E]"
                    : "px-1 pt-3 pb-2 text-center text-sm leading-snug font-black text-[#25221E]"
                }
              >
                {heckle.caption}
              </p>
            </DrawnCard>
          </div>
        ))}
      </div>
    </section>
  );
}
