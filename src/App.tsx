import { AppProvider, useApp } from "./context/AppContext";
import { AuthScreen, BlockedScreen, SetupProfile, Splash, VerifyScreen } from "./screens/Auth";
import { Home } from "./screens/Home";
import { WifiOff } from "lucide-react";

function Gate() {
  const { authReady, user, profile, profileState, profileError, retry, online } = useApp();

  let body;
  if (!authReady) body = <Splash />;
  else if (!user) body = <AuthScreen />;
  else if (profileState === "loading") body = <Splash />;
  else if (profileState === "error") body = <Splash text={profileError} onRetry={retry} />;
  else if (profileState === "missing") body = <SetupProfile />;
  else if (profile && profile.status !== "active") body = <BlockedScreen status={profile.status} reason={profile.statusReason} />;
  else if (!user.emailVerified) body = <VerifyScreen />;
  else body = <Home />;

  return (
    <div className="h-full flex flex-col">
      {!online && (
        <div className="bg-amber-500/90 text-black text-xs font-semibold py-1.5 flex items-center justify-center gap-2 z-[70]">
          <WifiOff size={14} /> You're offline — messages will send when you reconnect
        </div>
      )}
      <div className="flex-1 min-h-0">{body}</div>
    </div>
  );
}

export default function App() {
  return (
    <AppProvider>
      <Gate />
    </AppProvider>
  );
}
