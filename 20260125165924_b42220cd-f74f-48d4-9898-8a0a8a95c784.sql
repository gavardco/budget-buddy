-- Table pour les opérations (projets lourds)
CREATE TABLE public.operations (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  nom TEXT NOT NULL,
  description TEXT,
  budget_prevu NUMERIC DEFAULT 0,
  date_debut DATE,
  date_fin DATE,
  statut TEXT NOT NULL DEFAULT 'en_cours' CHECK (statut IN ('planifie', 'en_cours', 'termine', 'annule')),
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Ajouter le lien operation_id aux demandes
ALTER TABLE public.demandes
ADD COLUMN operation_id UUID REFERENCES public.operations(id);

-- Activer RLS
ALTER TABLE public.operations ENABLE ROW LEVEL SECURITY;

-- Tout le monde peut voir les opérations
CREATE POLICY "Tout le monde peut voir les opérations"
ON public.operations
FOR SELECT
USING (true);

-- Seul admin peut gérer les opérations
CREATE POLICY "Admin peut gérer les opérations"
ON public.operations
FOR ALL
USING (has_role(auth.uid(), 'admin'::app_role));

-- Trigger pour updated_at
CREATE TRIGGER update_operations_updated_at
BEFORE UPDATE ON public.operations
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();