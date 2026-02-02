-- =====================================================
-- SCHEMA DE L'APPLICATION DE GESTION BUDGETAIRE
-- =====================================================

-- 1. Enum pour les rôles utilisateurs
CREATE TYPE public.app_role AS ENUM ('admin', 'responsable', 'agent', 'finance');

-- 2. Enum pour les statuts des demandes
CREATE TYPE public.demande_statut AS ENUM ('brouillon', 'soumis', 'valide', 'refuse', 'retourne');

-- 3. Enum pour les catégories de budget
CREATE TYPE public.budget_categorie AS ENUM ('investissement', 'fonctionnement');

-- 4. Enum pour les statuts des campagnes
CREATE TYPE public.campagne_statut AS ENUM ('ouverte', 'fermee');

-- =====================================================
-- TABLE: SERVICES
-- =====================================================
CREATE TABLE public.services (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    nom_service TEXT NOT NULL UNIQUE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- TABLE: PROFILES (lié à auth.users)
-- =====================================================
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    nom TEXT,
    prenom TEXT,
    service_id UUID REFERENCES public.services(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- TABLE: USER_ROLES (RBAC)
-- =====================================================
CREATE TABLE public.user_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role app_role NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    UNIQUE (user_id, role)
);

-- =====================================================
-- TABLE: CAMPAGNES BUDGETAIRES
-- =====================================================
CREATE TABLE public.campagnes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    nom TEXT NOT NULL,
    date_debut DATE NOT NULL,
    date_fin DATE NOT NULL,
    statut campagne_statut NOT NULL DEFAULT 'ouverte',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- TABLE: DEMANDES BUDGETAIRES
-- =====================================================
CREATE TABLE public.demandes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    campagne_id UUID NOT NULL REFERENCES public.campagnes(id) ON DELETE CASCADE,
    service_id UUID NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
    categorie budget_categorie NOT NULL,
    description TEXT NOT NULL,
    justification TEXT,
    budget_ttc DECIMAL(15, 2) NOT NULL DEFAULT 0,
    budget_valide DECIMAL(15, 2),
    statut demande_statut NOT NULL DEFAULT 'brouillon',
    commentaire_finance TEXT,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- TABLE: DEPENSES
-- =====================================================
CREATE TABLE public.depenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    campagne_id UUID NOT NULL REFERENCES public.campagnes(id) ON DELETE CASCADE,
    service_id UUID NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
    demande_id UUID REFERENCES public.demandes(id) ON DELETE SET NULL,
    date_depense DATE NOT NULL DEFAULT CURRENT_DATE,
    description TEXT NOT NULL,
    montant_ttc DECIMAL(15, 2) NOT NULL DEFAULT 0,
    fournisseur TEXT,
    piece_jointe_url TEXT,
    piece_jointe_nom TEXT,
    created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- TABLE: AUDIT LOGS
-- =====================================================
CREATE TABLE public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    table_name TEXT NOT NULL,
    record_id UUID NOT NULL,
    action TEXT NOT NULL,
    old_data JSONB,
    new_data JSONB,
    changed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    changed_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- =====================================================
-- FONCTION: has_role (pour les politiques RLS)
-- =====================================================
CREATE OR REPLACE FUNCTION public.has_role(_user_id UUID, _role app_role)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = _user_id
      AND role = _role
  )
$$;

-- =====================================================
-- FONCTION: get_user_service_id (pour RLS)
-- =====================================================
CREATE OR REPLACE FUNCTION public.get_user_service_id(_user_id UUID)
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT service_id
  FROM public.profiles
  WHERE user_id = _user_id
$$;

-- =====================================================
-- FONCTION: is_admin_or_finance
-- =====================================================
CREATE OR REPLACE FUNCTION public.is_admin_or_finance(_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles
    WHERE user_id = _user_id
      AND role IN ('admin', 'finance')
  )
$$;

-- =====================================================
-- TRIGGER: Mise à jour automatique updated_at
-- =====================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_services_updated_at
    BEFORE UPDATE ON public.services
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_profiles_updated_at
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_campagnes_updated_at
    BEFORE UPDATE ON public.campagnes
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_demandes_updated_at
    BEFORE UPDATE ON public.demandes
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_depenses_updated_at
    BEFORE UPDATE ON public.depenses
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- =====================================================
-- TRIGGER: Audit automatique pour demandes
-- =====================================================
CREATE OR REPLACE FUNCTION public.log_demande_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, new_data, changed_by)
        VALUES ('demandes', NEW.id, 'INSERT', to_jsonb(NEW), NEW.created_by);
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, old_data, new_data, changed_by)
        VALUES ('demandes', NEW.id, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW), NEW.updated_by);
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, old_data, changed_by)
        VALUES ('demandes', OLD.id, 'DELETE', to_jsonb(OLD), OLD.updated_by);
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE TRIGGER audit_demandes
    AFTER INSERT OR UPDATE OR DELETE ON public.demandes
    FOR EACH ROW EXECUTE FUNCTION public.log_demande_changes();

-- =====================================================
-- TRIGGER: Audit automatique pour dépenses
-- =====================================================
CREATE OR REPLACE FUNCTION public.log_depense_changes()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, new_data, changed_by)
        VALUES ('depenses', NEW.id, 'INSERT', to_jsonb(NEW), NEW.created_by);
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, old_data, new_data, changed_by)
        VALUES ('depenses', NEW.id, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW), NEW.updated_by);
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO public.audit_logs (table_name, record_id, action, old_data, changed_by)
        VALUES ('depenses', OLD.id, 'DELETE', to_jsonb(OLD), OLD.updated_by);
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE TRIGGER audit_depenses
    AFTER INSERT OR UPDATE OR DELETE ON public.depenses
    FOR EACH ROW EXECUTE FUNCTION public.log_depense_changes();

-- =====================================================
-- TRIGGER: Création automatique du profil
-- =====================================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (user_id, email)
    VALUES (NEW.id, NEW.email);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- =====================================================
-- ENABLE ROW LEVEL SECURITY
-- =====================================================
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campagnes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.demandes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.depenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- =====================================================
-- RLS POLICIES: SERVICES
-- =====================================================
CREATE POLICY "Tout le monde peut voir les services"
    ON public.services FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Seul admin peut modifier les services"
    ON public.services FOR ALL
    TO authenticated
    USING (public.has_role(auth.uid(), 'admin'));

-- =====================================================
-- RLS POLICIES: PROFILES
-- =====================================================
CREATE POLICY "Les utilisateurs voient leur profil"
    ON public.profiles FOR SELECT
    TO authenticated
    USING (user_id = auth.uid() OR public.is_admin_or_finance(auth.uid()));

CREATE POLICY "Les utilisateurs peuvent modifier leur profil"
    ON public.profiles FOR UPDATE
    TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

CREATE POLICY "Admin peut tout faire sur les profils"
    ON public.profiles FOR ALL
    TO authenticated
    USING (public.has_role(auth.uid(), 'admin'));

-- =====================================================
-- RLS POLICIES: USER_ROLES
-- =====================================================
CREATE POLICY "Utilisateurs voient leurs rôles"
    ON public.user_roles FOR SELECT
    TO authenticated
    USING (user_id = auth.uid() OR public.has_role(auth.uid(), 'admin'));

CREATE POLICY "Seul admin peut gérer les rôles"
    ON public.user_roles FOR ALL
    TO authenticated
    USING (public.has_role(auth.uid(), 'admin'));

-- =====================================================
-- RLS POLICIES: CAMPAGNES
-- =====================================================
CREATE POLICY "Tout le monde peut voir les campagnes"
    ON public.campagnes FOR SELECT
    TO authenticated
    USING (true);

CREATE POLICY "Seul admin peut modifier les campagnes"
    ON public.campagnes FOR ALL
    TO authenticated
    USING (public.has_role(auth.uid(), 'admin'));

-- =====================================================
-- RLS POLICIES: DEMANDES
-- =====================================================
CREATE POLICY "Voir ses demandes ou toutes si admin/finance"
    ON public.demandes FOR SELECT
    TO authenticated
    USING (
        service_id = public.get_user_service_id(auth.uid())
        OR public.is_admin_or_finance(auth.uid())
    );

CREATE POLICY "Créer demandes pour son service"
    ON public.demandes FOR INSERT
    TO authenticated
    WITH CHECK (
        service_id = public.get_user_service_id(auth.uid())
        AND created_by = auth.uid()
    );

CREATE POLICY "Modifier demandes de son service (responsable) ou tout (admin/finance)"
    ON public.demandes FOR UPDATE
    TO authenticated
    USING (
        (service_id = public.get_user_service_id(auth.uid()) AND public.has_role(auth.uid(), 'responsable'))
        OR public.is_admin_or_finance(auth.uid())
    );

CREATE POLICY "Supprimer demandes de son service (brouillon uniquement)"
    ON public.demandes FOR DELETE
    TO authenticated
    USING (
        (service_id = public.get_user_service_id(auth.uid()) AND statut = 'brouillon')
        OR public.has_role(auth.uid(), 'admin')
    );

-- =====================================================
-- RLS POLICIES: DEPENSES
-- =====================================================
CREATE POLICY "Voir ses dépenses ou toutes si admin/finance"
    ON public.depenses FOR SELECT
    TO authenticated
    USING (
        service_id = public.get_user_service_id(auth.uid())
        OR public.is_admin_or_finance(auth.uid())
    );

CREATE POLICY "Créer dépenses pour son service"
    ON public.depenses FOR INSERT
    TO authenticated
    WITH CHECK (
        service_id = public.get_user_service_id(auth.uid())
        AND created_by = auth.uid()
    );

CREATE POLICY "Modifier dépenses de son service"
    ON public.depenses FOR UPDATE
    TO authenticated
    USING (
        service_id = public.get_user_service_id(auth.uid())
        OR public.is_admin_or_finance(auth.uid())
    );

CREATE POLICY "Supprimer dépenses de son service"
    ON public.depenses FOR DELETE
    TO authenticated
    USING (
        service_id = public.get_user_service_id(auth.uid())
        OR public.has_role(auth.uid(), 'admin')
    );

-- =====================================================
-- RLS POLICIES: AUDIT LOGS
-- =====================================================
CREATE POLICY "Admin et finance peuvent voir l'audit"
    ON public.audit_logs FOR SELECT
    TO authenticated
    USING (public.is_admin_or_finance(auth.uid()));

-- =====================================================
-- INDEXES pour les performances
-- =====================================================
CREATE INDEX idx_demandes_campagne ON public.demandes(campagne_id);
CREATE INDEX idx_demandes_service ON public.demandes(service_id);
CREATE INDEX idx_demandes_statut ON public.demandes(statut);
CREATE INDEX idx_depenses_campagne ON public.depenses(campagne_id);
CREATE INDEX idx_depenses_service ON public.depenses(service_id);
CREATE INDEX idx_depenses_demande ON public.depenses(demande_id);
CREATE INDEX idx_audit_logs_table ON public.audit_logs(table_name);
CREATE INDEX idx_audit_logs_record ON public.audit_logs(record_id);
CREATE INDEX idx_profiles_service ON public.profiles(service_id);
CREATE INDEX idx_user_roles_user ON public.user_roles(user_id);

-- =====================================================
-- DONNEES INITIALES: Services de démonstration
-- =====================================================
INSERT INTO public.services (nom_service) VALUES
    ('Voirie'),
    ('Espaces verts'),
    ('Bâtiments'),
    ('Administration'),
    ('Sports et culture'),
    ('Petite enfance');

-- =====================================================
-- DONNEES INITIALES: Campagne budgétaire 2026
-- =====================================================
INSERT INTO public.campagnes (nom, date_debut, date_fin, statut) VALUES
    ('Budget 2026', '2026-01-01', '2026-12-31', 'ouverte');