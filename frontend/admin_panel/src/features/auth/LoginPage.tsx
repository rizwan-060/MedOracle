import { useState } from "react";
import { Navigate, useLocation, useNavigate } from "react-router-dom";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { Activity, Lock } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { loginSchema, type LoginForm } from "@/lib/schemas";
import { signIn } from "@/app/session";
import { useAuth, isAdminUser } from "@/lib/authStore";
import { ApiError } from "@/lib/apiClient";
import { DISCLAIMER, USE_MOCKS } from "@/lib/constants";

export function LoginPage() {
  const { accessToken, user } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [error, setError] = useState<{ status?: number; message: string } | null>(null);
  const { register, handleSubmit, formState: { errors, isSubmitting } } = useForm<LoginForm>({ resolver: zodResolver(loginSchema), defaultValues: { email: "", password: "" } });

  if (accessToken && isAdminUser(user)) return <Navigate to="/" replace />;

  async function onSubmit(values: LoginForm) {
    setError(null);
    try {
      await signIn(values.email, values.password);
      navigate((location.state as { from?: string } | null)?.from ?? "/", { replace: true });
    } catch (e) {
      if (e instanceof ApiError) setError({ status: e.status, message: e.status === 403 ? `Permission denied: ${e.message}` : e.message });
      else setError({ message: "Unexpected error while signing in." });
    }
  }

  return (
    <div className="grid min-h-full place-items-center bg-background p-4">
      <Card className="w-full max-w-md">
        <CardHeader className="items-center text-center">
          <span className="mb-2 grid size-11 place-items-center rounded-xl bg-primary text-primary-foreground"><Activity className="size-5" /></span>
          <CardTitle className="text-lg">MedOracle Admin Console</CardTitle>
          <CardDescription>Administrators and clinical-governance reviewers only</CardDescription>
        </CardHeader>
        <CardContent>
          <form className="space-y-4" onSubmit={handleSubmit(onSubmit)} noValidate>
            <div className="space-y-1.5">
              <Label htmlFor="email">Email</Label>
              <Input id="email" type="email" autoComplete="username" {...register("email")} aria-invalid={!!errors.email} />
              {errors.email && <p className="text-xs text-destructive" role="alert">{errors.email.message}</p>}
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="password">Password</Label>
              <Input id="password" type="password" autoComplete="current-password" {...register("password")} aria-invalid={!!errors.password} />
              {errors.password && <p className="text-xs text-destructive" role="alert">{errors.password.message}</p>}
            </div>
            {error && <p role="alert" className="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive">{error.message}</p>}
            <Button type="submit" className="w-full" disabled={isSubmitting}><Lock />{isSubmitting ? "Signing in…" : "Sign in"}</Button>
          </form>
          {USE_MOCKS && (
            <p className="mt-4 rounded-md bg-muted px-3 py-2 text-xs text-muted-foreground">
              Mock mode: <code>admin@medoracle.local</code> / <code>admin123</code> (admin) · <code>patient@example.com</code> / <code>patient123</code> (non-admin → permission denied).
            </p>
          )}
          <p className="mt-4 text-center text-[11px] text-muted-foreground">{DISCLAIMER}</p>
        </CardContent>
      </Card>
    </div>
  );
}
