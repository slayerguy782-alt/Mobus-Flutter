import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import {
  onAuthStateChanged,
  signInWithEmailAndPassword,
  signOut as firebaseSignOut,
  type User,
} from 'firebase/auth';
import { auth } from '@/lib/firebase';
import {
  dispatchFirestoreApi,
  syncFirebaseUserProfile,
} from '@/lib/firestore-api';

export type MoBussRole =
  | 'mobuss_super_admin'
  | 'operations_manager'
  | 'fleet_manager'
  | 'school_account_manager'
  | 'finance_officer'
  | 'safety_support_agent'
  | 'school_admin'
  | 'driver'
  | 'vehicle_owner'
  | 'parent_guardian';

export interface AuthDbUser {
  id: number;
  uid: string;
  username?: string | null;
  email: string;
  fullName: string;
  phone: string | null;
  primaryRole: MoBussRole;
  active: boolean;
  schoolId: number | null;
  driverId: number | null;
  ownerId: number | null;
}

export interface AuthCapabilities {
  canAccessAdmin: boolean;
  canAccessSchoolPortal: boolean;
  canAccessDriverApp: boolean;
  canManageRbac: boolean;
}

interface AuthContextValue {
  firebaseUser: User | null;
  dbUser: AuthDbUser | null;
  isAuthenticated: boolean;
  school: { id: number; name: string; municipality: string } | null;
  capabilities: AuthCapabilities;
  loading: boolean;
  authError: string | null;
  signInWithEmail: (params: { email: string; password: string }) => Promise<void>;
  signOut: () => Promise<void>;
  refreshProfile: () => Promise<void>;
  getAuthToken: () => Promise<string | null>;
  apiFetch: <T = unknown>(input: string, init?: RequestInit) => Promise<T>;
}

const DEFAULT_CAPABILITIES: AuthCapabilities = {
  canAccessAdmin: false,
  canAccessSchoolPortal: false,
  canAccessDriverApp: false,
  canManageRbac: false,
};

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [firebaseUser, setFirebaseUser] = useState<User | null>(null);
  const [dbUser, setDbUser] = useState<AuthDbUser | null>(null);
  const [school, setSchool] = useState<{ id: number; name: string; municipality: string } | null>(null);
  const [capabilities, setCapabilities] = useState<AuthCapabilities>(DEFAULT_CAPABILITIES);
  const [loading, setLoading] = useState(true);
  const [authError, setAuthError] = useState<string | null>(null);
  const dbUserRef = useRef<AuthDbUser | null>(null);
  dbUserRef.current = dbUser;

  const hydrateFromFirebaseUser = useCallback(async (user: User) => {
    try {
      setAuthError(null);
      const synced = await syncFirebaseUserProfile({
        uid: user.uid,
        email: user.email || `${user.uid}@mobuss.ao`,
        displayName: user.displayName || user.email?.split('@')[0] || 'Utilizador MôBus',
        emailVerified: Boolean(user.emailVerified),
      });
      setDbUser(synced.user);
      setSchool(synced.school);
      setCapabilities(synced.capabilities);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Falha ao sincronizar perfil Firebase.';
      setAuthError(msg);
      setDbUser(null);
      setSchool(null);
      setCapabilities(DEFAULT_CAPABILITIES);
    }
  }, []);

  useEffect(() => {
    let active = true;
    const unsubscribe = onAuthStateChanged(auth, async (user) => {
      if (!active) return;
      if (user) {
        setFirebaseUser(user);
        await hydrateFromFirebaseUser(user);
      } else {
        setFirebaseUser(null);
        setDbUser(null);
        setSchool(null);
        setCapabilities(DEFAULT_CAPABILITIES);
      }
      if (active) setLoading(false);
    });
    return () => {
      active = false;
      unsubscribe();
    };
  }, [hydrateFromFirebaseUser]);

  const signInWithEmail = useCallback(
    async ({ email, password }: { email: string; password: string }) => {
      setAuthError(null);
      const raw = email.trim();
      const identifier = raw.includes('@') ? raw : `${raw.toLowerCase()}@mobus.com`;
      try {
        const cred = await signInWithEmailAndPassword(auth, identifier, password);
        if (cred.user) {
          await hydrateFromFirebaseUser(cred.user);
        }
      } catch (err) {
        const code = (err as { code?: string })?.code ?? '';
        const message =
          code === 'auth/operation-not-allowed' || code === 'auth/configuration-not-found'
            ? 'Início de sessão por e-mail/palavra-passe ainda não está ativado no Firebase Console. Ative Email/Password em Authentication → Sign-in method.'
            : code === 'auth/invalid-credential' || code === 'auth/user-not-found' || code === 'auth/wrong-password'
            ? 'Credenciais inválidas. Confirme o utilizador e palavra-passe em Firebase Authentication (ex.: admin@mobus.com).'
            : err instanceof Error
            ? err.message
            : 'Credenciais inválidas.';
        setAuthError(message);
        throw new Error(message);
      }
    },
    [hydrateFromFirebaseUser]
  );

  const signOut = useCallback(async () => {
    await firebaseSignOut(auth).catch(() => null);
    setFirebaseUser(null);
    setDbUser(null);
    setSchool(null);
    setCapabilities(DEFAULT_CAPABILITIES);
  }, []);

  const getAuthToken = useCallback(async (): Promise<string | null> => {
    if (auth.currentUser) {
      return await auth.currentUser.getIdToken();
    }
    return null;
  }, []);

  const refreshProfile = useCallback(async () => {
    if (auth.currentUser) {
      await hydrateFromFirebaseUser(auth.currentUser);
    }
  }, [hydrateFromFirebaseUser]);

  const apiFetch = useCallback(
    async <T = unknown>(input: string, init?: RequestInit): Promise<T> => {
      const current = dbUserRef.current;
      if (!current) {
        throw new Error('Sessão não iniciada.');
      }
      return (await dispatchFirestoreApi(current, input, init)) as T;
    },
    []
  );

  const isAuthenticated = Boolean(dbUser);

  return (
    <AuthContext.Provider
      value={{
        firebaseUser,
        dbUser,
        isAuthenticated,
        school,
        capabilities,
        loading,
        authError,
        signInWithEmail,
        signOut,
        refreshProfile,
        getAuthToken,
        apiFetch,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) {
    throw new Error('useAuth deve ser usado dentro de AuthProvider.');
  }
  return ctx;
}

export const ROLE_LABELS: Record<MoBussRole, string> = {
  mobuss_super_admin: 'Super Admin MôBus',
  operations_manager: 'Gestor de Operações',
  fleet_manager: 'Gestor de Frota',
  school_account_manager: 'Gestor de Contas Escolares',
  finance_officer: 'Oficial Financeiro',
  safety_support_agent: 'Agente Segurança & SOS',
  school_admin: 'Administrador Escolar',
  driver: 'Motorista Oficial',
  vehicle_owner: 'Proprietário Parceiro',
  parent_guardian: 'Encarregado de Educação',
};
