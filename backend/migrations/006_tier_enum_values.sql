DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'subscription_tier') THEN
        ALTER TYPE subscription_tier ADD VALUE IF NOT EXISTS 'trial';
        ALTER TYPE subscription_tier ADD VALUE IF NOT EXISTS 'basic';
    END IF;
END$$;