-- AutoAds AI - Supabase PostgreSQL Schema with RLS

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE SCHEMA IF NOT EXISTS private;

-- 1. User Profiles (linked to Supabase Auth)
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL DEFAULT '',
    email TEXT UNIQUE,
    default_currency TEXT NOT NULL DEFAULT 'INR' CHECK (default_currency IN ('INR', 'USD')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. User Workspace Settings (persists dashboard controls per user)
CREATE TABLE public.workspace_settings (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    currency TEXT NOT NULL DEFAULT 'INR' CHECK (currency IN ('INR', 'USD')),
    budget_inr NUMERIC(12, 2) NOT NULL DEFAULT 150000,
    target_leads INT NOT NULL DEFAULT 500,
    ai_engine_on BOOLEAN NOT NULL DEFAULT TRUE,
    goal TEXT NOT NULL DEFAULT 'max_leads' CHECK (goal IN ('max_leads', 'high_quality', 'balanced')),
    selected_format_ids TEXT[] NOT NULL DEFAULT ARRAY['meta_wa', 'meta_form', 'meta_reels', 'g_search', 'g_pmax', 'yt_skip', 'yt_shorts', 'wa_ctwa'],
    auto_pause_high_cpl BOOLEAN NOT NULL DEFAULT TRUE,
    whatsapp_alerts BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Linked Ad Accounts (Multiple FB, IG, Google, YT, WA accounts)
CREATE TABLE public.linked_ad_accounts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    platform TEXT NOT NULL CHECK (platform IN ('facebook', 'instagram', 'google', 'youtube', 'whatsapp')),
    account_name TEXT NOT NULL,
    external_account_id TEXT NOT NULL,
    is_selected BOOLEAN NOT NULL DEFAULT TRUE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, platform, external_account_id)
);

-- 3b. Private OAuth Tokens (never exposed via Data API)
CREATE TABLE private.ad_account_tokens (
    linked_account_id UUID PRIMARY KEY REFERENCES public.linked_ad_accounts(id) ON DELETE CASCADE,
    access_token TEXT NOT NULL,
    refresh_token TEXT,
    token_expires_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Campaigns
CREATE TABLE public.campaigns (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    linked_account_id UUID REFERENCES public.linked_ad_accounts(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    platform TEXT NOT NULL CHECK (platform IN ('facebook', 'instagram', 'google', 'youtube', 'whatsapp')),
    account_name TEXT NOT NULL,
    daily_budget_inr NUMERIC(12, 2) NOT NULL DEFAULT 500,
    target_leads INT NOT NULL DEFAULT 50,
    leads_count INT NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'Active' CHECK (status IN ('Active', 'Paused')),
    roi TEXT NOT NULL DEFAULT '3.9x',
    formats TEXT[] NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. Campaign Metrics Hourly
CREATE TABLE public.campaign_metrics_hourly (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    campaign_id UUID NOT NULL REFERENCES public.campaigns(id) ON DELETE CASCADE,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    impressions INT NOT NULL DEFAULT 0,
    clicks INT NOT NULL DEFAULT 0,
    leads_count INT NOT NULL DEFAULT 0,
    spend NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    cpl NUMERIC(10, 2) NOT NULL DEFAULT 0.00
);

-- 6. Leads
CREATE TABLE public.leads (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    campaign_id UUID REFERENCES public.campaigns(id) ON DELETE SET NULL,
    external_lead_id TEXT,
    full_name TEXT,
    phone TEXT,
    email TEXT,
    source_platform TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. Automation Logs
CREATE TABLE public.automation_logs (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    campaign_id UUID REFERENCES public.campaigns(id) ON DELETE CASCADE,
    action TEXT NOT NULL,
    old_value JSONB,
    new_value JSONB,
    reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_linked_accounts_user ON public.linked_ad_accounts (user_id);
CREATE INDEX idx_campaigns_user_status ON public.campaigns (user_id, status);
CREATE INDEX idx_campaigns_linked_account ON public.campaigns (linked_account_id);
CREATE INDEX idx_metrics_campaign_time ON public.campaign_metrics_hourly (campaign_id, recorded_at DESC);
CREATE INDEX idx_metrics_user ON public.campaign_metrics_hourly (user_id);
CREATE INDEX idx_leads_user_created ON public.leads (user_id, created_at DESC);
CREATE INDEX idx_leads_campaign ON public.leads (campaign_id);
CREATE INDEX idx_logs_user_created ON public.automation_logs (user_id, created_at DESC);
CREATE INDEX idx_logs_campaign ON public.automation_logs (campaign_id);

-- Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workspace_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.linked_ad_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.ad_account_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaigns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaign_metrics_hourly ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.automation_logs ENABLE ROW LEVEL SECURITY;

-- RLS Policies: profiles
CREATE POLICY "profiles_select_own" ON public.profiles FOR SELECT TO authenticated
    USING ((select auth.uid()) = id);
CREATE POLICY "profiles_insert_own" ON public.profiles FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = id);
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
    USING ((select auth.uid()) = id) WITH CHECK ((select auth.uid()) = id);

-- RLS Policies: workspace_settings
CREATE POLICY "settings_select_own" ON public.workspace_settings FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "settings_insert_own" ON public.workspace_settings FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "settings_update_own" ON public.workspace_settings FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);

-- RLS Policies: linked_ad_accounts
CREATE POLICY "accounts_select_own" ON public.linked_ad_accounts FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "accounts_insert_own" ON public.linked_ad_accounts FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "accounts_update_own" ON public.linked_ad_accounts FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "accounts_delete_own" ON public.linked_ad_accounts FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

-- RLS Policies: campaigns
CREATE POLICY "campaigns_select_own" ON public.campaigns FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "campaigns_insert_own" ON public.campaigns FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "campaigns_update_own" ON public.campaigns FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "campaigns_delete_own" ON public.campaigns FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

-- RLS Policies: campaign_metrics_hourly
CREATE POLICY "metrics_select_own" ON public.campaign_metrics_hourly FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "metrics_insert_own" ON public.campaign_metrics_hourly FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

-- RLS Policies: leads
CREATE POLICY "leads_select_own" ON public.leads FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "leads_insert_own" ON public.leads FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

-- RLS Policies: automation_logs
CREATE POLICY "logs_select_own" ON public.automation_logs FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "logs_insert_own" ON public.automation_logs FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

-- Auto-create profile & workspace_settings on signup
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.profiles (id, name, email)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data ->> 'name', split_part(COALESCE(NEW.email, ''), '@', 1)),
        NEW.email
    )
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.workspace_settings (user_id)
    VALUES (NEW.id)
    ON CONFLICT (user_id) DO NOTHING;

    RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION private.handle_new_user();

-- Phase 2: Creatives and Audiences tables with RLS
CREATE TABLE public.creatives (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    format_type TEXT NOT NULL DEFAULT 'video' CHECK (format_type IN ('video', 'image', 'whatsapp', 'carousel')),
    platform TEXT NOT NULL DEFAULT 'facebook' CHECK (platform IN ('facebook', 'instagram', 'google', 'youtube', 'whatsapp')),
    ctr NUMERIC(5, 2) NOT NULL DEFAULT 3.50,
    status TEXT NOT NULL DEFAULT 'Testing' CHECK (status IN ('Winner', 'Testing', 'Top Performer', 'Paused')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.audiences (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    reach_label TEXT NOT NULL DEFAULT '1L Reach',
    synced_platforms TEXT[] NOT NULL DEFAULT ARRAY['facebook', 'google'],
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_creatives_user ON public.creatives (user_id, created_at DESC);
CREATE INDEX idx_audiences_user ON public.audiences (user_id, created_at DESC);

ALTER TABLE public.creatives ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audiences ENABLE ROW LEVEL SECURITY;

CREATE POLICY "creatives_select_own" ON public.creatives FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "creatives_insert_own" ON public.creatives FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "creatives_update_own" ON public.creatives FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "creatives_delete_own" ON public.creatives FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

CREATE POLICY "audiences_select_own" ON public.audiences FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);
CREATE POLICY "audiences_insert_own" ON public.audiences FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "audiences_update_own" ON public.audiences FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY "audiences_delete_own" ON public.audiences FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

-- Media upload columns & Storage bucket for Creatives
ALTER TABLE public.creatives
    ADD COLUMN IF NOT EXISTS media_url TEXT,
    ADD COLUMN IF NOT EXISTS media_path TEXT;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'ad-creatives',
    'ad-creatives',
    true,
    52428800,
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/quicktime', 'video/webm']
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE POLICY "ad_creatives_select_own"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'ad-creatives' AND (storage.foldername(name))[1] = (select auth.uid())::text);

CREATE POLICY "ad_creatives_insert_own"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'ad-creatives' AND (storage.foldername(name))[1] = (select auth.uid())::text);

CREATE POLICY "ad_creatives_update_own"
ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'ad-creatives' AND (storage.foldername(name))[1] = (select auth.uid())::text)
WITH CHECK (bucket_id = 'ad-creatives' AND (storage.foldername(name))[1] = (select auth.uid())::text);

CREATE POLICY "ad_creatives_delete_own"
ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'ad-creatives' AND (storage.foldername(name))[1] = (select auth.uid())::text);
