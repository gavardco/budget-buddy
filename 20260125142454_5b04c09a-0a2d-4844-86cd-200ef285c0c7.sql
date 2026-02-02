-- Mettre à jour la politique INSERT sur demandes pour permettre aux admins de créer pour n'importe quel service
DROP POLICY IF EXISTS "Créer demandes pour son service" ON public.demandes;

CREATE POLICY "Créer demandes pour son service ou admin" 
ON public.demandes 
FOR INSERT 
WITH CHECK (
  -- Admin peut créer pour n'importe quel service
  has_role(auth.uid(), 'admin'::app_role)
  OR 
  -- Autres utilisateurs créent uniquement pour leur propre service
  ((service_id = get_user_service_id(auth.uid())) AND (created_by = auth.uid()))
);