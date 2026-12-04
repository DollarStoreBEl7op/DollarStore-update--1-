
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const SUPABASE_URL = 'https://afzyerpeoirbcxwymsqg.supabase.co';

const SUPABASE_ANON_KEY = 'sb_publishable_2HPQNM4lN_XHKizbIORz_A_qhLRfLdA';

export const supabase = createClient(
  SUPABASE_URL,
  SUPABASE_ANON_KEY
);
