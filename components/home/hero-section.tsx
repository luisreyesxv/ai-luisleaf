"use client";
import Link from "next/link";
import { Button } from "@/components/ui/button";
import { DrawablyUnderline, DrawablyHighlight } from "drawably/react";
import { DrawnHighlight } from "../drawably/drawn-highlight";

export function HeroSection() {
  return (
    <div className="max-w-2xl">
      <div className="mb-7 inline-flex -rotate-2 items-center gap-2 rounded-md border-2 border-border-strong bg-secondary px-4 py-2 text-sm font-extrabold shadow-[3px_3px_0_#25221e]">
        <span aria-hidden="true">✦</span>
        GOOD FRIENDS. TERRIBLE CLUES.
      </div>

      <h1 className="text-6xl font-black leading-[0.98] tracking-[-0.065em] sm:text-7xl lg:text-8xl">
        Words are
        <br />
        <span className="relative inline-block text-primary uppercase">
          <DrawnHighlight
            width={0.2}
            roughness={3.5}
            fill="var(--surface)"
            className="px-4"
          >
            <DrawablyUnderline
              stroke="currentColor"
              boil={1}
              width={5}
              roughness={3}
            >
              overrated.
            </DrawablyUnderline>
          </DrawnHighlight>
        </span>
      </h1>

      <p className="mt-9 max-w-lg text-lg leading-8 text-muted sm:text-xl">
        Describe it. Act it out. Give one tiny clue. Get your friends together
        for three rounds of chaotic, laugh-until-you-cry fun.
      </p>

      <div className="mt-10 flex flex-col gap-4 sm:flex-row">
        <Link href="/dashboard">
          <Button variant="primary" className="font-black!">
            Create a room
            <span aria-hidden="true" className="text-xl">
              ↗
            </span>
          </Button>
        </Link>

        <Link href="/join">
          <Button variant="secondary">
            Join a room
            <span aria-hidden="true" className="text-xl">
              →
            </span>
          </Button>
        </Link>
      </div>
    </div>
  );
}
