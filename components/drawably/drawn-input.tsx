"use client";

import { useState } from "react";
import type { ComponentProps } from "react";
import { DrawablyInput } from "drawably/react";

import { DRAWABLY_DEFAULTS } from "@/components/ui/drawably/config";

type DrawnInputProps = ComponentProps<typeof DrawablyInput> & {
  wrapperClassName?: string;
};

export function DrawnInput({
  wrapperClassName = "",
  className = "",
  onFocus,
  onBlur,
  ...props
}: DrawnInputProps) {
  const [isFocused, setIsFocused] = useState(false);

  return (
    <div className={`w-full min-w-0 ${wrapperClassName}`}>
      <DrawablyInput
        roughness={1.0}
        {...DRAWABLY_DEFAULTS}
        {...props}
        stroke={isFocused ? "var(--primary)" : "currentColor"}
        onFocus={(event) => {
          setIsFocused(true);
          onFocus?.(event);
        }}
        onBlur={(event) => {
          setIsFocused(false);
          onBlur?.(event);
        }}
        className={`w-full min-w-0 ${className}`}
      />
    </div>
  );
}
