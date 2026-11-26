import { z } from "zod";

export const submitWordSchema = z.object({
  gameId: z.string().uuid(),

  word: z
    .string()
    .transform((value) => value.trim().replace(/\s+/g, " "))
    .pipe(
      z
        .string()
        .min(1, "Enter a word.")
        .max(40, "Keep your entry under 40 characters."),
    ),
});

export type SubmitWordInput = z.infer<typeof submitWordSchema>;
