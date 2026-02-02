-- Ajouter la colonne domaine à la table demandes
ALTER TABLE public.demandes ADD COLUMN domaine text NULL;

-- Créer un enum pour les domaines du service technique
COMMENT ON COLUMN public.demandes.domaine IS 'Domaine applicable uniquement au Service Technique: service technique, bâtiment, cadre de vie, voirie, réseaux eaux pluviales';