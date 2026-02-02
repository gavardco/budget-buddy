-- Ajouter le lien operation_id aux dépenses
ALTER TABLE public.depenses
ADD COLUMN operation_id UUID REFERENCES public.operations(id);