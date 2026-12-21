import { authApi } from "@/lib/api";
import { ApiError } from "@/lib/apiClient";
import { authStore, isAdminUser } from "@/lib/authStore";

/** Login -> /auth/me -> admin check. Non-admin accounts are signed out immediately (403 Permission Denied). */
export async function signIn(email: string, password: string) {
  const token = await authApi.login(email, password);
  authStore.set({ accessToken: token.access_token, refreshToken: token.refresh_token, user: null });
  try {
    const user = await authApi.me();
    if (!isAdminUser(user)) {
      authStore.clear();
      throw new ApiError(403, "This account does not have administrator privileges (is_admin / role missing). Admin role assignment is done via backend CLI/seed scripts only.");
    }
    authStore.set({ user });
    return user;
  } catch (e) {
    authStore.clear();
    throw e;
  }
}
export const signOut = () => authStore.clear();
