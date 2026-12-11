"use server";

import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";

const signUpSchema = z
  .object({
    email: z.string().trim().email().max(254),
    password: z.string().min(8).max(128),
    confirmPassword: z.string(),
  })
  .refine((data) => data.password === data.confirmPassword, {
    path: ["confirmPassword"],
  });

const signInSchema = z.object({
  email: z.string().trim().email().max(254),
  password: z.string().min(1).max(128),
});

export async function signUpAction(formData: FormData) {
  const parsed = signUpSchema.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
    confirmPassword: formData.get("confirmPassword"),
  });

  if (!parsed.success) {
    console.error("[signUpAction] Validation failed:", parsed.error.flatten());
    redirect("/sign-up?error=invalid");
  }

  const email = parsed.data.email.toLowerCase();

  console.info("[signUpAction] Attempting signup:", email);

  const supabase = await createClient();

  const siteUrl = process.env.NEXT_PUBLIC_SITE_URL ?? "http://127.0.0.1:3000";

  const { data, error } = await supabase.auth.signUp({
    email,
    password: parsed.data.password,
    options: {
      emailRedirectTo: `${siteUrl}/auth/confirm?next=/dashboard`,
    },
  });

  if (error) {
    console.error("[signUpAction] Supabase signup failed:", {
      email,
      message: error.message,
      status: error.status,
      code: error.code,
    });

    redirect("/sign-up?error=signup");
  }

  console.info("[signUpAction] Signup response:", {
    email,
    userCreated: Boolean(data.user),
    sessionCreated: Boolean(data.session),
    identitiesCount: data.user?.identities?.length ?? 0,
  });

  if (data.session) {
    redirect("/dashboard");
  }

  redirect("/sign-up?message=check-email");
}

export async function signInAction(formData: FormData) {
  const parsed = signInSchema.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
  });

  if (!parsed.success) {
    redirect("/sign-in?error=credentials");
  }

  const supabase = await createClient();

  const { error } = await supabase.auth.signInWithPassword({
    email: parsed.data.email.toLowerCase(),
    password: parsed.data.password,
  });

  if (error) {
    console.error("[signInAction] Supabase sign-in failed:", {
      message: error.message,
      status: error.status,
      code: error.code,
    });

    redirect("/sign-in?error=credentials");
  }

  redirect("/dashboard");
}

export async function signOutAction() {
  const supabase = await createClient();

  const { error } = await supabase.auth.signOut();

  if (error) {
    console.error("[signOutAction] Supabase sign-out failed:", {
      message: error.message,
      status: error.status,
      code: error.code,
    });
  }

  redirect("/sign-in?message=signed-out");
}
