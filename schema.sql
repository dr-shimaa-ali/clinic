-- ============================================================================
-- نظام إدارة العيادة - schema كامل لمخطط public
-- عيادة د. شيماء علي
--
-- الملف ده مولد من الكتالوجات الحية لقاعدة البيانات (pg_catalog / information_schema)
-- بتاريخ 2026-12-23، وبيغطي: الأنواع، الجداول، القيود، الفهارس، الـview،
-- الدوال (74)، الـtriggers، تفعيل RLS، السياسات، وصلاحيات الجداول.
--
-- مفيش فيه أي بيانات مرضى ولا أي مفتاح أو سر.
--
-- مهم: نفّذ الأقسام بالترتيب من 1 لـ12. القيم الافتراضية اللي بتعتمد على دوال
-- (clinic_id DEFAULT my_clinic()) بتتضبط في القسم 6ب بعد إنشاء الدوال، لأن
-- الجداول والدوال بيعتمدوا على بعض.
--
-- إعادة التوليد لو الـschema اتغير:
--   supabase db dump --schema public -f db/schema.sql
-- أو استعلامات الكتالوج الموجودة في القسم 12.
-- ============================================================================

-- الامتدادات (مدارة من Supabase، مش جزء من المخطط):
--   plpgsql, pgcrypto, uuid-ossp, pg_stat_statements, supabase_vault

-- ============================================================================
-- 1) الأنواع (ENUM)
-- ============================================================================
CREATE TYPE pay_method AS ENUM ('cash', 'visa', 'instapay', 'ewallet', 'credit');
CREATE TYPE user_role AS ENUM ('admin', 'receptionist');
CREATE TYPE visit_status AS ENUM ('waiting', 'arrived', 'in_progress', 'finished', 'skipped', 'cancelled');
CREATE TYPE visit_type AS ENUM ('exam', 'consult');

-- ============================================================================
-- 2) الجداول
-- ============================================================================
-- عمود clinic_id في الجداول من غير DEFAULT هنا؛ القيمة الافتراضية my_clinic() بتتضبط في القسم 6ب.
CREATE TABLE public.audit_log (
  id bigint NOT NULL GENERATED ALWAYS AS IDENTITY,
  at timestamp with time zone DEFAULT now() NOT NULL,
  actor uuid,
  action text NOT NULL,
  table_name text NOT NULL,
  record_id text,
  old_data jsonb,
  new_data jsonb,
  clinic_id uuid
);

CREATE TABLE public.backup_status (
  id integer DEFAULT 1 NOT NULL,
  last_backup_at timestamp with time zone,
  patients_count integer,
  visits_count integer,
  payments_count integer
);

CREATE TABLE public.clinic_settings (
  clinic_id uuid NOT NULL,
  exam_fee numeric(10,2) DEFAULT 0 NOT NULL,
  consult_fee numeric(10,2) DEFAULT 0 NOT NULL,
  urgent_fee numeric(10,2) DEFAULT 0 NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.clinics (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  name text NOT NULL,
  doctor_name text,
  active boolean DEFAULT true NOT NULL,
  next_patient_no integer DEFAULT 10001 NOT NULL,
  next_booking_no integer DEFAULT 100001 NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.credit_ledger (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  clinic_id uuid NOT NULL,
  patient_id uuid NOT NULL,
  visit_id uuid,
  amount numeric(10,2) NOT NULL,
  kind text NOT NULL,
  method pay_method,
  reason text,
  created_by uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.doctor_status (
  id integer DEFAULT 1 NOT NULL,
  arrived boolean DEFAULT false NOT NULL,
  status_date date,
  arrived_at timestamp with time zone,
  reception_started_at timestamp with time zone,
  work_ended_at timestamp with time zone,
  updated_by uuid,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  clinic_id uuid NOT NULL
);

CREATE TABLE public.patients (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  patient_no bigint NOT NULL,
  full_name text NOT NULL,
  phone text NOT NULL,
  phone_norm text DEFAULT regexp_replace(phone, '\D'::text, ''::text, 'g'::text),
  admin_notes text,
  created_by uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  clinic_id uuid NOT NULL,
  phone2 text,
  pregnancy_status text DEFAULT 'unknown'::text NOT NULL
);

CREATE TABLE public.payments (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  visit_id uuid NOT NULL,
  amount numeric(10,2) NOT NULL,
  method pay_method NOT NULL,
  paid_at timestamp with time zone DEFAULT now() NOT NULL,
  note text,
  created_by uuid,
  voided_at timestamp with time zone,
  voided_by uuid,
  void_reason text,
  clinic_id uuid NOT NULL
);

CREATE TABLE public.profiles (
  id uuid NOT NULL,
  full_name text DEFAULT ''::text NOT NULL,
  role user_role DEFAULT 'receptionist'::user_role NOT NULL,
  active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  email text,
  permissions jsonb DEFAULT '{"book": true, "edit_fee": false, "postpone": true, "send_link": true, "credit_add": true, "queue_late": true, "queue_skip": true, "use_credit": true, "view_money": true, "add_charges": true, "book_urgent": true, "queue_arrive": true, "view_history": true, "view_reviews": false, "cancel_visits": true, "edit_patients": true, "follow_absent": true, "queue_restore": true, "take_payments": true, "edit_pregnancy": true, "follow_balance": true, "manage_refunds": false, "follow_pregnant": true, "queue_start_finish": true}'::jsonb NOT NULL,
  clinic_id uuid,
  is_owner boolean DEFAULT false NOT NULL,
  current_clinic_id uuid
);

CREATE TABLE public.schedule_exceptions (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  exc_date date NOT NULL,
  kind text NOT NULL,
  start_time time without time zone,
  end_time time without time zone,
  note text,
  created_by uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  clinic_id uuid NOT NULL
);

CREATE TABLE public.screen_keys (
  clinic_id uuid NOT NULL,
  key text DEFAULT substr(md5(((random())::text || (clock_timestamp())::text)), 1, 12) NOT NULL,
  settings jsonb DEFAULT '{"late": true, "next": true, "absent": true, "current": true, "present": true}'::jsonb NOT NULL
);

CREATE TABLE public.visit_adjustments (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  clinic_id uuid NOT NULL,
  visit_id uuid NOT NULL,
  kind text NOT NULL,
  amount numeric(10,2) NOT NULL,
  method pay_method,
  reason text NOT NULL,
  created_by uuid,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.visit_reviews (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  clinic_id uuid NOT NULL,
  visit_id uuid NOT NULL,
  patient_id uuid NOT NULL,
  rating integer NOT NULL,
  comment text,
  is_read boolean DEFAULT false NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.visits (
  id uuid DEFAULT gen_random_uuid() NOT NULL,
  booking_no bigint NOT NULL,
  patient_id uuid NOT NULL,
  visit_date date NOT NULL,
  visit_type visit_type NOT NULL,
  queue_no integer,
  status visit_status DEFAULT 'waiting'::visit_status NOT NULL,
  fee numeric(10,2) DEFAULT 0 NOT NULL,
  admin_notes text,
  tracking_token text DEFAULT encode(gen_random_bytes(24), 'hex'::text) NOT NULL,
  link_closed_at timestamp with time zone,
  booked_at timestamp with time zone DEFAULT now() NOT NULL,
  arrived_at timestamp with time zone,
  started_at timestamp with time zone,
  finished_at timestamp with time zone,
  created_by uuid,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  pregnancy_status text DEFAULT 'unknown'::text NOT NULL,
  postponed_to uuid,
  postponed_to_date date,
  postponed_from uuid,
  postponed_from_date date,
  clinic_id uuid NOT NULL,
  sort_key numeric NOT NULL,
  is_urgent boolean DEFAULT false NOT NULL,
  late boolean DEFAULT false NOT NULL,
  booking_source text DEFAULT 'in_person'::text NOT NULL,
  queue_slot text,
  requested_time text,
  first_queue_no integer
);

CREATE TABLE public.weekly_schedule (
  weekday smallint NOT NULL,
  is_open boolean DEFAULT false NOT NULL,
  start_time time without time zone,
  end_time time without time zone,
  clinic_id uuid NOT NULL
);

-- ============================================================================
-- 3) القيود (مفاتيح، فريدة، تحقق)
-- ============================================================================
ALTER TABLE schedule_exceptions ADD CONSTRAINT exc_clinic_date_uq UNIQUE (clinic_id, exc_date);
ALTER TABLE patients ADD CONSTRAINT patients_clinic_no_uq UNIQUE (clinic_id, patient_no);
ALTER TABLE screen_keys ADD CONSTRAINT screen_keys_key_key UNIQUE (key);
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_visit_id_key UNIQUE (visit_id);
ALTER TABLE visits ADD CONSTRAINT visits_clinic_booking_uq UNIQUE (clinic_id, booking_no);
ALTER TABLE visits ADD CONSTRAINT visits_clinic_date_queue_uq UNIQUE (clinic_id, visit_date, queue_no);
ALTER TABLE visits ADD CONSTRAINT visits_tracking_token_key UNIQUE (tracking_token);
ALTER TABLE audit_log ADD CONSTRAINT audit_log_pkey PRIMARY KEY (id);
ALTER TABLE backup_status ADD CONSTRAINT backup_status_pkey PRIMARY KEY (id);
ALTER TABLE clinic_settings ADD CONSTRAINT clinic_settings_pkey PRIMARY KEY (clinic_id);
ALTER TABLE clinics ADD CONSTRAINT clinics_pkey PRIMARY KEY (id);
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_pkey PRIMARY KEY (id);
ALTER TABLE doctor_status ADD CONSTRAINT doctor_status_pkey PRIMARY KEY (clinic_id);
ALTER TABLE patients ADD CONSTRAINT patients_pkey PRIMARY KEY (id);
ALTER TABLE payments ADD CONSTRAINT payments_pkey PRIMARY KEY (id);
ALTER TABLE profiles ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);
ALTER TABLE schedule_exceptions ADD CONSTRAINT schedule_exceptions_pkey PRIMARY KEY (id);
ALTER TABLE screen_keys ADD CONSTRAINT screen_keys_pkey PRIMARY KEY (clinic_id);
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_pkey PRIMARY KEY (id);
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_pkey PRIMARY KEY (id);
ALTER TABLE visits ADD CONSTRAINT visits_pkey PRIMARY KEY (id);
ALTER TABLE weekly_schedule ADD CONSTRAINT weekly_schedule_pkey PRIMARY KEY (clinic_id, weekday);
ALTER TABLE clinic_settings ADD CONSTRAINT clinic_settings_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES patients(id);
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_visit_id_fkey FOREIGN KEY (visit_id) REFERENCES visits(id);
ALTER TABLE doctor_status ADD CONSTRAINT doctor_status_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE doctor_status ADD CONSTRAINT doctor_status_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES profiles(id);
ALTER TABLE patients ADD CONSTRAINT patients_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE patients ADD CONSTRAINT patients_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE payments ADD CONSTRAINT payments_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE payments ADD CONSTRAINT payments_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE payments ADD CONSTRAINT payments_visit_id_fkey FOREIGN KEY (visit_id) REFERENCES visits(id);
ALTER TABLE payments ADD CONSTRAINT payments_voided_by_fkey FOREIGN KEY (voided_by) REFERENCES profiles(id);
ALTER TABLE profiles ADD CONSTRAINT profiles_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE profiles ADD CONSTRAINT profiles_current_clinic_id_fkey FOREIGN KEY (current_clinic_id) REFERENCES clinics(id);
ALTER TABLE profiles ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE schedule_exceptions ADD CONSTRAINT schedule_exceptions_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE schedule_exceptions ADD CONSTRAINT schedule_exceptions_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE screen_keys ADD CONSTRAINT screen_keys_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_visit_id_fkey FOREIGN KEY (visit_id) REFERENCES visits(id);
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES patients(id);
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_visit_id_fkey FOREIGN KEY (visit_id) REFERENCES visits(id);
ALTER TABLE visits ADD CONSTRAINT visits_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE visits ADD CONSTRAINT visits_created_by_fkey FOREIGN KEY (created_by) REFERENCES profiles(id);
ALTER TABLE visits ADD CONSTRAINT visits_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES patients(id);
ALTER TABLE visits ADD CONSTRAINT visits_postponed_from_fkey FOREIGN KEY (postponed_from) REFERENCES visits(id);
ALTER TABLE visits ADD CONSTRAINT visits_postponed_to_fkey FOREIGN KEY (postponed_to) REFERENCES visits(id);
ALTER TABLE weekly_schedule ADD CONSTRAINT weekly_schedule_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id);
ALTER TABLE backup_status ADD CONSTRAINT backup_status_id_check CHECK ((id = 1));
ALTER TABLE clinic_settings ADD CONSTRAINT clinic_settings_consult_fee_check CHECK ((consult_fee >= (0)::numeric));
ALTER TABLE clinic_settings ADD CONSTRAINT clinic_settings_exam_fee_check CHECK ((exam_fee >= (0)::numeric));
ALTER TABLE clinic_settings ADD CONSTRAINT clinic_settings_urgent_fee_check CHECK ((urgent_fee >= (0)::numeric));
ALTER TABLE clinics ADD CONSTRAINT clinics_name_check CHECK ((length(TRIM(BOTH FROM name)) > 0));
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_amount_check CHECK ((amount <> (0)::numeric));
ALTER TABLE credit_ledger ADD CONSTRAINT credit_ledger_kind_check CHECK ((kind = ANY (ARRAY['deposit'::text, 'use'::text, 'withdraw'::text, 'refund_in'::text, 'void_return'::text])));
ALTER TABLE patients ADD CONSTRAINT patients_full_name_check CHECK ((length(TRIM(BOTH FROM full_name)) > 0));
ALTER TABLE patients ADD CONSTRAINT patients_phone_check CHECK ((length(TRIM(BOTH FROM phone)) > 0));
ALTER TABLE patients ADD CONSTRAINT patients_pregnancy_status_check CHECK ((pregnancy_status = ANY (ARRAY['pregnant'::text, 'not_pregnant'::text, 'unknown'::text])));
ALTER TABLE payments ADD CONSTRAINT payments_amount_check CHECK ((amount > (0)::numeric));
ALTER TABLE payments ADD CONSTRAINT payments_check CHECK (((voided_at IS NULL) = (void_reason IS NULL)));
ALTER TABLE schedule_exceptions ADD CONSTRAINT schedule_exceptions_kind_check CHECK ((kind = ANY (ARRAY['extra_open'::text, 'closed'::text])));
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_amount_check CHECK ((amount > (0)::numeric));
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_kind_check CHECK ((kind = ANY (ARRAY['charge'::text, 'refund'::text])));
ALTER TABLE visit_adjustments ADD CONSTRAINT visit_adjustments_reason_check CHECK ((length(TRIM(BOTH FROM reason)) > 0));
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_comment_check CHECK (((comment IS NULL) OR (length(comment) <= 1000)));
ALTER TABLE visit_reviews ADD CONSTRAINT visit_reviews_rating_check CHECK (((rating >= 1) AND (rating <= 5)));
ALTER TABLE visits ADD CONSTRAINT visits_booking_source_check CHECK ((booking_source = ANY (ARRAY['in_person'::text, 'phone'::text])));
ALTER TABLE visits ADD CONSTRAINT visits_fee_check CHECK ((fee >= (0)::numeric));
ALTER TABLE visits ADD CONSTRAINT visits_pregnancy_status_check CHECK ((pregnancy_status = ANY (ARRAY['pregnant'::text, 'not_pregnant'::text, 'unknown'::text])));
ALTER TABLE visits ADD CONSTRAINT visits_queue_no_check CHECK ((queue_no > 0));
ALTER TABLE visits ADD CONSTRAINT visits_queue_slot_check CHECK ((queue_slot = ANY (ARRAY['early'::text, 'late'::text])));
ALTER TABLE visits ADD CONSTRAINT visits_urgent_or_numbered CHECK ((is_urgent OR (queue_no IS NOT NULL) OR (status = 'cancelled'::visit_status)));
ALTER TABLE weekly_schedule ADD CONSTRAINT weekly_schedule_check CHECK (((NOT is_open) OR ((start_time IS NOT NULL) AND (end_time IS NOT NULL) AND (end_time > start_time))));
ALTER TABLE weekly_schedule ADD CONSTRAINT weekly_schedule_weekday_check CHECK (((weekday >= 0) AND (weekday <= 6)));

-- ============================================================================
-- 4) الفهارس الإضافية
-- ============================================================================
CREATE INDEX payments_visit_idx ON public.payments USING btree (visit_id);
CREATE INDEX audit_at_idx ON public.audit_log USING btree (at DESC);
CREATE INDEX visits_patient_idx ON public.visits USING btree (patient_id);
CREATE INDEX visits_date_idx ON public.visits USING btree (visit_date, status);
CREATE UNIQUE INDEX one_in_progress_per_day ON public.visits USING btree (clinic_id, visit_date) WHERE (status = 'in_progress'::visit_status);
CREATE INDEX patients_phone_idx ON public.patients USING btree (phone_norm);
CREATE INDEX patients_name_idx ON public.patients USING btree (lower(full_name));
CREATE INDEX adj_visit_idx ON public.visit_adjustments USING btree (visit_id);
CREATE INDEX credit_patient_idx ON public.credit_ledger USING btree (patient_id);

-- ============================================================================
-- 5) الـview
-- ============================================================================
CREATE OR REPLACE VIEW visit_accounts AS SELECT v.id AS visit_id, (v.fee + COALESCE(a.charges, (0)::numeric)) AS fee, (COALESCE(p.paid, (0)::numeric) - COALESCE(a.refunds, (0)::numeric)) AS paid, ((v.fee + COALESCE(a.charges, (0)::numeric)) - (COALESCE(p.paid, (0)::numeric) - COALESCE(a.refunds, (0)::numeric))) AS remaining, CASE WHEN (((COALESCE(p.paid, (0)::numeric) - COALESCE(a.refunds, (0)::numeric)) <= (0)::numeric) AND ((v.fee + COALESCE(a.charges, (0)::numeric)) > (0)::numeric)) THEN 'unpaid'::text WHEN ((COALESCE(p.paid, (0)::numeric) - COALESCE(a.refunds, (0)::numeric)) < (v.fee + COALESCE(a.charges, (0)::numeric))) THEN 'partial'::text ELSE 'paid'::text END AS pay_status, v.clinic_id FROM ((visits v LEFT JOIN ( SELECT payments.visit_id, sum(payments.amount) AS paid FROM payments WHERE (payments.voided_at IS NULL) GROUP BY payments.visit_id) p ON ((p.visit_id = v.id))) LEFT JOIN ( SELECT visit_adjustments.visit_id, sum(visit_adjustments.amount) FILTER (WHERE (visit_adjustments.kind = 'charge'::text)) AS charges, sum(visit_adjustments.amount) FILTER (WHERE (visit_adjustments.kind = 'refund'::text)) AS refunds FROM visit_adjustments GROUP BY visit_adjustments.visit_id) a ON ((a.visit_id = v.id)));

-- ============================================================================
-- 6) الدوال (74)
-- ============================================================================
-- كل الدوال SECURITY DEFINER ومحددة search_path = public إلا الـtriggers البسيطة.
CREATE OR REPLACE FUNCTION public.accounts_report(p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic();
begin
 perform require_admin();
 if p_to < p_from then raise exception 'تاريخ النهاية قبل البداية'; end if;
 if p_to - p_from > 1100 then raise exception 'الفترة طويلة جدًا'; end if;
 return jsonb_build_object(
 'visits', coalesce((select jsonb_agg(jsonb_build_object(
 'visit_id', v.id, 'booking_no', v.booking_no, 'visit_date', v.visit_date, 'queue_no', v.queue_no,
 'urgent', v.is_urgent, 'source', v.booking_source, 'patient_no', p.patient_no, 'name', p.full_name, 'phone', p.phone,
 'type', v.visit_type, 'status', v.status, 'postponed', v.postponed_to is not null,
 'fee', a.fee, 'paid', a.paid, 'remaining', a.remaining, 'pay_status', a.pay_status)
 order by v.visit_date, v.sort_key)
 from visits v join patients p on p.id = v.patient_id join visit_accounts a on a.visit_id = v.id
 where v.clinic_id = c and v.visit_date between p_from and p_to), '[]'::jsonb),
 -- حركة النقدية الفعلية (موجب = مقبوض، سالب = مصروف/مرتجع). لا تشمل الدفع من الرصيد لأنه محسوب عند الإيداع
 'payments', coalesce((select jsonb_agg(x.r order by x.r ->> 'paid_at') from (
 select jsonb_build_object('paid_at', pay.paid_at, 'amount', pay.amount, 'method', pay.method, 'name', p.full_name,
 'booking_no', v.booking_no, 'kind', 'payment', 'voided', pay.voided_at is not null, 'void_reason', pay.void_reason) r
 from payments pay join visits v on v.id = pay.visit_id join patients p on p.id = v.patient_id
 where pay.clinic_id = c and pay.method::text <> 'credit'
 and (pay.paid_at at time zone 'Africa/Cairo')::date between p_from and p_to
 union all
 select jsonb_build_object('paid_at', cl.created_at, 'amount', cl.amount, 'method', cl.method, 'name', p.full_name,
 'booking_no', null, 'kind', 'deposit', 'voided', false, 'void_reason', cl.reason)
 from credit_ledger cl join patients p on p.id = cl.patient_id
 where cl.clinic_id = c and cl.kind = 'deposit' and (cl.created_at at time zone 'Africa/Cairo')::date between p_from and p_to
 union all
 select jsonb_build_object('paid_at', ad.created_at, 'amount', -ad.amount, 'method', ad.method, 'name', p.full_name,
 'booking_no', v.booking_no, 'kind', 'refund', 'voided', false, 'void_reason', ad.reason)
 from visit_adjustments ad join visits v on v.id = ad.visit_id join patients p on p.id = v.patient_id
 where ad.clinic_id = c and ad.kind = 'refund' and ad.method::text <> 'credit'
 and (ad.created_at at time zone 'Africa/Cairo')::date between p_from and p_to
 union all
 select jsonb_build_object('paid_at', cl.created_at, 'amount', cl.amount, 'method', cl.method, 'name', p.full_name,
 'booking_no', null, 'kind', 'withdraw', 'voided', false, 'void_reason', cl.reason)
 from credit_ledger cl join patients p on p.id = cl.patient_id
 where cl.clinic_id = c and cl.kind = 'withdraw' and (cl.created_at at time zone 'Africa/Cairo')::date between p_from and p_to
 ) x), '[]'::jsonb),
 'credit_uses', coalesce((select jsonb_agg(jsonb_build_object('paid_at', pay.paid_at, 'amount', pay.amount, 'name', p.full_name,
 'booking_no', v.booking_no, 'voided', pay.voided_at is not null) order by pay.paid_at)
 from payments pay join visits v on v.id = pay.visit_id join patients p on p.id = v.patient_id
 where pay.clinic_id = c and pay.method::text = 'credit'
 and (pay.paid_at at time zone 'Africa/Cairo')::date between p_from and p_to), '[]'::jsonb),
 'charges', coalesce((select jsonb_agg(jsonb_build_object('at', ad.created_at, 'amount', ad.amount, 'name', p.full_name,
 'booking_no', v.booking_no, 'reason', ad.reason) order by ad.created_at)
 from visit_adjustments ad join visits v on v.id = ad.visit_id join patients p on p.id = v.patient_id
 where ad.clinic_id = c and ad.kind = 'charge'
 and (ad.created_at at time zone 'Africa/Cairo')::date between p_from and p_to), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.add_adjustment(p_visit_id uuid, p_kind text, p_amount numeric, p_method pay_method DEFAULT NULL::pay_method, p_reason text DEFAULT NULL::text)
 RETURNS visit_adjustments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if p_kind = 'charge' then perform require_perm('add_charges'); end if;
 return add_adjustment_core(p_visit_id, p_kind, p_amount, p_method, p_reason);
end $function$;

CREATE OR REPLACE FUNCTION public.add_adjustment_core(p_visit_id uuid, p_kind text, p_amount numeric, p_method pay_method DEFAULT NULL::pay_method, p_reason text DEFAULT NULL::text)
 RETURNS visit_adjustments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; paid numeric; r visit_adjustments;
begin
 if p_kind = 'charge' then perform require_perm('manage_payments');
 elsif p_kind = 'refund' then perform require_perm('manage_refunds');
 else raise exception 'نوع العملية غير معروف'; end if;
 if p_amount is null or p_amount <= 0 then raise exception 'المبلغ يجب أن يكون أكبر من صفر'; end if;
 if coalesce(trim(p_reason), '') = '' then raise exception 'سبب العملية مطلوب'; end if;
 select * into v from visits where id = p_visit_id and clinic_id = my_clinic() for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.status = 'cancelled' then raise exception 'لا يمكن تعديل حساب حجز ملغي'; end if;
 if p_kind = 'refund' then
 if p_method is null then raise exception 'اختاري طريقة إرجاع المبلغ'; end if;
 select a.paid into paid from visit_accounts a where a.visit_id = p_visit_id;
 if p_amount > paid then raise exception 'المبلغ أكبر من المدفوع فعليًا (%)', paid; end if;
 if p_method::text = 'credit' then
 insert into credit_ledger (patient_id, visit_id, amount, kind, reason, created_by)
 values (v.patient_id, v.id, p_amount, 'refund_in', trim(p_reason), auth.uid());
 end if;
 end if;
 insert into visit_adjustments (visit_id, kind, amount, method, reason, created_by)
 values (p_visit_id, p_kind, p_amount, case when p_kind = 'refund' then p_method end, trim(p_reason), auth.uid())
 returning * into r;
 return r;
end $function$;

CREATE OR REPLACE FUNCTION public.add_credit(p_patient_id uuid, p_amount numeric, p_method pay_method, p_note text DEFAULT NULL::text)
 RETURNS credit_ledger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin perform require_perm('credit_add'); return add_credit_core(p_patient_id, p_amount, p_method, p_note); end $function$;

CREATE OR REPLACE FUNCTION public.add_credit_core(p_patient_id uuid, p_amount numeric, p_method pay_method, p_note text DEFAULT NULL::text)
 RETURNS credit_ledger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r credit_ledger;
begin
 perform require_perm('manage_payments');
 if p_amount is null or p_amount <= 0 then raise exception 'المبلغ يجب أن يكون أكبر من صفر'; end if;
 if p_method::text = 'credit' then raise exception 'اختاري طريقة دفع صحيحة'; end if;
 if not exists (select 1 from patients where id = p_patient_id and clinic_id = my_clinic()) then
 raise exception 'المريضة غير موجودة';
 end if;
 insert into credit_ledger (patient_id, amount, kind, method, reason, created_by)
 values (p_patient_id, p_amount, 'deposit', p_method, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
 returning * into r;
 return r;
end $function$;

CREATE OR REPLACE FUNCTION public.add_payment(p_visit_id uuid, p_amount numeric, p_method pay_method, p_note text DEFAULT NULL::text)
 RETURNS payments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_perm('take_payments');
 if p_method::text = 'credit' then perform require_perm('use_credit'); end if;
 return add_payment_core(p_visit_id, p_amount, p_method, p_note);
end $function$;

CREATE OR REPLACE FUNCTION public.add_payment_core(p_visit_id uuid, p_amount numeric, p_method pay_method, p_note text DEFAULT NULL::text)
 RETURNS payments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; rem numeric; bal numeric; p payments;
begin
 perform require_perm('manage_payments');
 if p_amount is null or p_amount <= 0 then raise exception 'المبلغ يجب أن يكون أكبر من صفر'; end if;
 select * into v from visits where id = p_visit_id and clinic_id = my_clinic() for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.status = 'cancelled' then raise exception 'لا يمكن تسجيل دفعة على حجز ملغي'; end if;
 select a.remaining into rem from visit_accounts a where a.visit_id = p_visit_id;
 if p_amount > rem then raise exception 'المبلغ أكبر من المتبقي (%)', rem; end if;
 if p_method::text = 'credit' then
 perform pg_advisory_xact_lock(hashtext('credit:' || v.patient_id::text));
 select coalesce(sum(amount), 0) into bal from credit_ledger where patient_id = v.patient_id;
 if p_amount > bal then raise exception 'رصيد المريضة لا يكفي (الرصيد: %)', bal; end if;
 insert into credit_ledger (patient_id, visit_id, amount, kind, created_by)
 values (v.patient_id, p_visit_id, -p_amount, 'use', auth.uid());
 end if;
 insert into payments (visit_id, amount, method, note, created_by)
 values (p_visit_id, p_amount, p_method, p_note, auth.uid()) returning * into p;
 return p;
end $function$;

CREATE OR REPLACE FUNCTION public.audit_row()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o jsonb; n jsonb; od jsonb; nd jsonb; cl uuid;
begin
 n := to_jsonb(new);
 cl := case when tg_table_name = 'clinics' then (n ->> 'id')::uuid
 else coalesce((n ->> 'clinic_id')::uuid, my_clinic()) end;
 if tg_op = 'UPDATE' then
 o := to_jsonb(old);
 select jsonb_object_agg(e.key, e.value), jsonb_object_agg(e.key, o -> e.key)
 into nd, od
 from jsonb_each(n) e
 where (o -> e.key) is distinct from e.value and e.key <> 'updated_at';
 if nd is null then return new; end if;
 insert into audit_log (actor, action, table_name, record_id, old_data, new_data, clinic_id)
 values (auth.uid(), tg_op, tg_table_name, coalesce(n ->> 'id', n ->> 'weekday', n ->> 'clinic_id'), od, nd, cl);
 return new;
 end if;
 insert into audit_log (actor, action, table_name, record_id, old_data, new_data, clinic_id)
 values (auth.uid(), tg_op, tg_table_name, coalesce(n ->> 'id', n ->> 'weekday', n ->> 'clinic_id'), null, n, cl);
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.audit_search(p_from date, p_to date, p_table text DEFAULT NULL::text, p_actor uuid DEFAULT NULL::uuid, p_before bigint DEFAULT NULL::bigint, p_limit integer DEFAULT 60)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_admin();
 return coalesce((select jsonb_agg(to_jsonb(a) order by a.id desc) from (
 select * from audit_log l
 where l.clinic_id = my_clinic()
 and (l."at" at time zone 'Africa/Cairo')::date between p_from and p_to
 and (p_table is null or l.table_name = p_table)
 and (p_actor is null or l.actor = p_actor)
 and (p_before is null or l.id < p_before)
 order by l.id desc limit least(coalesce(p_limit, 60), 200)) a), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION public.block_changes()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin raise exception 'ممنوع حذف أو تعديل هذا السجل نهائيًا (%).', tg_table_name; end $function$;

CREATE OR REPLACE FUNCTION public.call_next(p_date date DEFAULT clinic_today())
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare j jsonb;
begin
 j := next_candidate(p_date);
 return start_visit((j ->> 'visit_id')::uuid);
end $function$;

CREATE OR REPLACE FUNCTION public.clinic_cash(p_clinic uuid, p_date date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 with moves as (
 select pay.method::text m, pay.amount a, pay.paid_at t from payments pay
 where pay.clinic_id = p_clinic and pay.voided_at is null and pay.method::text <> 'credit'
 union all select cl.method::text, cl.amount, cl.created_at from credit_ledger cl
 where cl.clinic_id = p_clinic and cl.kind = 'deposit'
 union all select ad.method::text, -ad.amount, ad.created_at from visit_adjustments ad
 where ad.clinic_id = p_clinic and ad.kind = 'refund' and ad.method::text <> 'credit'
 union all select cl.method::text, cl.amount, cl.created_at from credit_ledger cl
 where cl.clinic_id = p_clinic and cl.kind = 'withdraw'),
 by_m as (select m, sum(a) s from moves where (t at time zone 'Africa/Cairo')::date = p_date group by m)
 select jsonb_build_object('total', coalesce((select sum(s) from by_m), 0),
 'by_method', coalesce((select jsonb_object_agg(m, s) from by_m), '{}'::jsonb))
$function$;

CREATE OR REPLACE FUNCTION public.clinic_today(p_clinic uuid)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select coalesce(
 (select ds.status_date from doctor_status ds
 where ds.clinic_id = coalesce(p_clinic, my_clinic())
 and ds.arrived and ds.work_ended_at is null and ds.status_date is not null
 and ds.status_date < (now() at time zone 'Africa/Cairo')::date
 and (now() at time zone 'Africa/Cairo') < (ds.status_date + 1)::timestamp + interval '8 hours'
 limit 1),
 (now() at time zone 'Africa/Cairo')::date)
$function$;

CREATE OR REPLACE FUNCTION public.clinic_today()
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.clinic_today(null::uuid) $function$;

CREATE OR REPLACE FUNCTION public.create_visit(p_patient_id uuid, p_full_name text, p_phone text, p_visit_date date, p_visit_type visit_type, p_fee numeric DEFAULT NULL::numeric, p_notes text DEFAULT NULL::text, p_pregnancy text DEFAULT 'unknown'::text, p_urgent boolean DEFAULT false, p_source text DEFAULT 'in_person'::text, p_phone2 text DEFAULT NULL::text, p_position text DEFAULT 'auto'::text)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin if p_urgent then perform require_perm('book_urgent'); end if; return create_visit_core(p_patient_id, p_full_name, p_phone, p_visit_date, p_visit_type, p_fee, p_notes, p_pregnancy, p_urgent, p_source, p_phone2, p_position); end $function$;

CREATE OR REPLACE FUNCTION public.create_visit_core(p_patient_id uuid, p_full_name text, p_phone text, p_visit_date date, p_visit_type visit_type, p_fee numeric DEFAULT NULL::numeric, p_notes text DEFAULT NULL::text, p_pregnancy text DEFAULT 'unknown'::text, p_urgent boolean DEFAULT false, p_source text DEFAULT 'in_person'::text, p_phone2 text DEFAULT NULL::text, p_position text DEFAULT 'auto'::text)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); v_date date := p_visit_date; v_patient uuid; v_no int; v_bn int; v_q int; v_key numeric; v_fee numeric; st clinic_settings; v visits; n_norm int; k2 numeric; k3 numeric; lo numeric; v_slot text; ka numeric; kb numeric; n_act int; v_preg text; begin perform require_perm('book'); if p_position not in ('auto','early','middle','late') then raise exception 'موضع الحجز غير صحيح'; end if; if p_urgent then p_position := 'auto'; end if; if p_pregnancy not in ('pregnant','not_pregnant','unknown') then raise exception 'حالة الحمل غير صحيحة'; end if; if p_source not in ('in_person','phone') then raise exception 'مصدر الحجز غير صحيح'; end if; if p_urgent then v_date := clinic_today(); elsif v_date < clinic_today() then raise exception 'لا يمكن الحجز في تاريخ سابق'; elsif not is_clinic_open(v_date) then raise exception 'العيادة مغلقة في هذا اليوم. أضف يوم عمل استثنائي أولًا'; end if; perform pg_advisory_xact_lock(hashtext('queue:' || c::text || v_date::text)); if p_patient_id is null then if coalesce(trim(p_full_name), '') = '' or coalesce(trim(p_phone), '') = '' then raise exception 'الاسم ورقم الهاتف مطلوبان'; end if; update clinics set next_patient_no = next_patient_no + 1 where id = c returning next_patient_no - 1 into v_no; insert into patients (patient_no, full_name, phone, phone2, pregnancy_status, created_by) values (v_no, trim(p_full_name), trim(p_phone), nullif(trim(coalesce(p_phone2, '')), ''), p_pregnancy, auth.uid()) returning id into v_patient; else select id into v_patient from patients where id = p_patient_id and clinic_id = c; if not found then raise exception 'المريضة غير موجودة'; end if; if p_pregnancy <> 'unknown' then update patients set pregnancy_status = p_pregnancy where id = v_patient and pregnancy_status <> p_pregnancy; end if; end if; select pregnancy_status into v_preg from patients where id = v_patient; if exists (select 1 from visits where clinic_id = c and patient_id = v_patient and visit_date = v_date and status in ('waiting','arrived','in_progress')) then raise exception 'لدى هذه المريضة حجز قائم في نفس اليوم'; end if; select * into st from clinic_settings where clinic_id = c; v_fee := case when p_urgent then coalesce(st.urgent_fee, 0) when p_visit_type = 'exam' then coalesce(st.exam_fee, 0) else coalesce(st.consult_fee, 0) end; if p_fee is not null and has_perm('edit_fee') then v_fee := p_fee; end if; if p_urgent then select count(*) into n_norm from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent; if n_norm >= 2 then select sort_key into k2 from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent order by sort_key offset 1 limit 1; select sort_key into k3 from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent order by sort_key offset 2 limit 1; select coalesce(max(sort_key), k2) into lo from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and is_urgent and sort_key > k2 and (k3 is null or sort_key < k3); lo := greatest(k2, coalesce(lo, k2)); v_key := case when k3 is null then lo + 0.5 else (lo + k3) / 2 end; else select coalesce(max(sort_key), 0) + 1 into v_key from visits where clinic_id = c and visit_date = v_date; end if; v_q := null; else select coalesce(max(queue_no), 0) + 1, coalesce(max(sort_key), 0) + 1 into v_q, v_key from visits where clinic_id = c and visit_date = v_date; if p_position = 'late' then v_slot := 'late'; elsif p_position = 'early' then v_slot := 'early'; select sort_key into kb from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent and queue_slot is distinct from 'early' order by sort_key limit 1; select max(sort_key) into ka from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent and queue_slot = 'early'; if kb is not null then v_key := case when ka is null then kb - 1 else (ka + kb) / 2 end; end if; elsif p_position = 'middle' then select count(*) into n_act from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent; if n_act >= 2 then select sort_key into ka from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent order by sort_key offset (n_act / 2 - 1) limit 1; select sort_key into kb from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent order by sort_key offset (n_act / 2) limit 1; v_key := (ka + kb) / 2; end if; else select min(sort_key) into kb from visits where clinic_id = c and visit_date = v_date and status in ('waiting','arrived') and not is_urgent and queue_slot = 'late'; if kb is not null then select max(sort_key) into ka from visits where clinic_id = c and visit_date = v_date and sort_key < kb; v_key := (coalesce(ka, kb - 2) + kb) / 2; end if; end if; end if; update clinics set next_booking_no = next_booking_no + 1 where id = c returning next_booking_no - 1 into v_bn; insert into visits (patient_id, visit_date, visit_type, queue_no, sort_key, status, arrived_at, fee, admin_notes, pregnancy_status, is_urgent, booking_source, booking_no, created_by, queue_slot) values (v_patient, v_date, p_visit_type, v_q, v_key, case when p_urgent then 'arrived'::visit_status else 'waiting'::visit_status end, case when p_urgent then now() end, v_fee, p_notes, v_preg, p_urgent, p_source, v_bn, auth.uid(), v_slot) returning * into v; if not p_urgent and (p_position <> 'auto' or exists (select 1 from visits where clinic_id = c and visit_date = v_date and queue_slot = 'late' and status in ('waiting','arrived'))) then perform renumber_day_core(c, v_date); select * into v from visits where id = v.id; end if; return v; end $function$;

CREATE OR REPLACE FUNCTION public.credit_balance(p_patient_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not (has_perm('manage_payments') or has_perm('view_money')) then
 raise exception 'ليس لديكِ صلاحية عرض الحسابات' using errcode = '42501';
 end if;
 return coalesce((select sum(amount) from credit_ledger where patient_id = p_patient_id and clinic_id = my_clinic()), 0);
end $function$;

CREATE OR REPLACE FUNCTION public.day_summary(p_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic(); r jsonb; m jsonb;
begin
 perform require_staff();
 r := jsonb_build_object(
 'total', (select count(*) from visits where clinic_id = c and visit_date = p_date and status <> 'cancelled'),
 'waiting', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'waiting'),
 'arrived', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'arrived'),
 'in_progress', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'in_progress'),
 'finished', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'finished'),
 'skipped', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'skipped'),
 'cancelled', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'cancelled' and postponed_to is null),
 'postponed', (select count(*) from visits where clinic_id = c and visit_date = p_date and status = 'cancelled' and postponed_to is not null),
 'urgent', (select count(*) from visits where clinic_id = c and visit_date = p_date and is_urgent and status <> 'cancelled'),
 'exams', (select count(*) from visits where clinic_id = c and visit_date = p_date and visit_type = 'exam' and status <> 'cancelled'),
 'consults', (select count(*) from visits where clinic_id = c and visit_date = p_date and visit_type = 'consult' and status <> 'cancelled'),
 'patients_total', (select count(*) from patients where clinic_id = c));
 if has_perm('view_money') then
 m := clinic_cash(c, p_date);
 r := r || jsonb_build_object('collected', (m ->> 'total')::numeric, 'by_method', m -> 'by_method',
 'outstanding', coalesce((select sum(a.remaining) from visit_accounts a join visits v on v.id = a.visit_id
 where v.clinic_id = c and v.visit_date = p_date and v.status <> 'cancelled'), 0));
 else
 r := r || jsonb_build_object('collected', null::numeric, 'outstanding', null::numeric);
 end if;
 return r;
end $function$;

CREATE OR REPLACE FUNCTION public.doctor_present(p_clinic uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select coalesce((select arrived and status_date = clinic_today(coalesce(p_clinic, my_clinic())) from doctor_status
 where clinic_id = coalesce(p_clinic, my_clinic())), false)
$function$;

CREATE OR REPLACE FUNCTION public.export_backup()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic(); allc boolean := is_owner();
begin
 perform require_admin();
 return jsonb_build_object(
 'exported_at', now(), 'all_clinics', allc,
 'clinics', coalesce((select jsonb_agg(to_jsonb(t)) from clinics t where allc or t.id = c), '[]'::jsonb),
 'clinic_settings', coalesce((select jsonb_agg(to_jsonb(t)) from clinic_settings t where allc or t.clinic_id = c), '[]'::jsonb),
 'patients', coalesce((select jsonb_agg(to_jsonb(t) order by t.clinic_id, t.patient_no) from patients t where allc or t.clinic_id = c), '[]'::jsonb),
 'visits', coalesce((select jsonb_agg(to_jsonb(t) order by t.clinic_id, t.visit_date, t.sort_key) from visits t where allc or t.clinic_id = c), '[]'::jsonb),
 'payments', coalesce((select jsonb_agg(to_jsonb(t) order by t.paid_at) from payments t where allc or t.clinic_id = c), '[]'::jsonb),
 'visit_adjustments', coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at) from visit_adjustments t where allc or t.clinic_id = c), '[]'::jsonb),
 'visit_reviews', coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at) from visit_reviews t where allc or t.clinic_id = c), '[]'::jsonb),
 'credit_ledger', coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at) from credit_ledger t where allc or t.clinic_id = c), '[]'::jsonb),
 'weekly_schedule', coalesce((select jsonb_agg(to_jsonb(t)) from weekly_schedule t where allc or t.clinic_id = c), '[]'::jsonb),
 'schedule_exceptions',coalesce((select jsonb_agg(to_jsonb(t) order by t.exc_date) from schedule_exceptions t where allc or t.clinic_id = c), '[]'::jsonb),
 'doctor_status', coalesce((select jsonb_agg(to_jsonb(t)) from doctor_status t where allc or t.clinic_id = c), '[]'::jsonb),
 'profiles', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'full_name', t.full_name, 'email', t.email, 'role', t.role, 'active', t.active, 'is_owner', t.is_owner, 'clinic_id', t.clinic_id, 'permissions', t.permissions))
 from profiles t where allc or t.clinic_id = c), '[]'::jsonb),
 'audit_log', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from audit_log t where allc or t.clinic_id = c), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.export_live()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic(); allc boolean := is_owner();
begin
 perform require_admin();
 return jsonb_build_object(
 'exported_at', now(),
 'clinics', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name)) from clinics t where allc or t.id = c), '[]'::jsonb),
 'patients', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'clinic_id', t.clinic_id, 'patient_no', t.patient_no, 'full_name', t.full_name,
 'phone', t.phone, 'phone2', t.phone2, 'pregnancy_status', t.pregnancy_status, 'admin_notes', t.admin_notes, 'created_at', t.created_at)
 order by t.clinic_id, t.patient_no) from patients t where allc or t.clinic_id = c), '[]'::jsonb),
 'visits', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'clinic_id', t.clinic_id, 'patient_id', t.patient_id, 'visit_date', t.visit_date,
 'visit_type', t.visit_type, 'queue_no', t.queue_no, 'is_urgent', t.is_urgent, 'status', t.status, 'fee', t.fee, 'booking_no', t.booking_no,
 'booking_source', t.booking_source, 'postponed_to', t.postponed_to, 'late', t.late))
 from visits t where allc or t.clinic_id = c), '[]'::jsonb),
 'payments', coalesce((select jsonb_agg(jsonb_build_object('clinic_id', t.clinic_id, 'visit_id', t.visit_id, 'amount', t.amount, 'method', t.method,
 'paid_at', t.paid_at, 'voided_at', t.voided_at, 'void_reason', t.void_reason))
 from payments t where allc or t.clinic_id = c), '[]'::jsonb),
 'visit_adjustments', coalesce((select jsonb_agg(jsonb_build_object('visit_id', t.visit_id, 'kind', t.kind, 'amount', t.amount))
 from visit_adjustments t where allc or t.clinic_id = c), '[]'::jsonb),
 'credit_ledger', coalesce((select jsonb_agg(jsonb_build_object('patient_id', t.patient_id, 'amount', t.amount))
 from credit_ledger t where allc or t.clinic_id = c), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.followup_list(p_kind text, p_days integer DEFAULT 30)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb; c uuid := my_clinic();
begin
 perform require_staff();
 if p_kind = 'pregnant' then
 perform require_perm('follow_pregnant');
 select coalesce(jsonb_agg(to_jsonb(x) order by x.last_visit), '[]'::jsonb) into r from (
 select p.id as patient_id, p.patient_no, p.full_name as name, p.phone,
 l.visit_date as last_visit, (clinic_today() - l.visit_date) as days_since
 from (select distinct on (patient_id) patient_id, visit_date from visits
 where clinic_id = c and status = 'finished' order by patient_id, visit_date desc, queue_no desc) l
 join patients p on p.id = l.patient_id
 where p.clinic_id = c and p.pregnancy_status = 'pregnant'
 and l.visit_date <= clinic_today() - greatest(coalesce(p_days, 30), 1)
 and not exists (select 1 from visits v where v.clinic_id = c and v.patient_id = l.patient_id
 and v.visit_date >= clinic_today() and v.status in ('waiting','arrived','in_progress'))
 ) x;
 elsif p_kind = 'balance' then
 perform require_perm('follow_balance');
 select coalesce(jsonb_agg(to_jsonb(x) order by x.visit_date), '[]'::jsonb) into r from (
 select v.id as visit_id, p.id as patient_id, p.full_name as name, p.phone, v.visit_date, a.fee, a.paid, a.remaining
 from visits v join patients p on p.id = v.patient_id join visit_accounts a on a.visit_id = v.id
 where v.clinic_id = c and v.status <> 'cancelled' and a.remaining > 0
 and (v.visit_date < clinic_today() or v.status = 'finished')
 ) x;
 elsif p_kind = 'absent' then
 perform require_perm('follow_absent');
 select coalesce(jsonb_agg(to_jsonb(x) order by x.visit_date desc), '[]'::jsonb) into r from (
 select v.id as visit_id, p.id as patient_id, p.patient_no, p.full_name as name, p.phone,
 v.visit_date, v.queue_no, v.status, v.visit_type
 from visits v join patients p on p.id = v.patient_id
 where v.clinic_id = c and v.visit_date < clinic_today() and v.status in ('waiting','arrived','skipped')
 ) x;
 else raise exception 'نوع قائمة غير معروف';
 end if;
 return r;
end $function$;

CREATE OR REPLACE FUNCTION public.get_display()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_staff();
 return queue_state_c(my_clinic(), clinic_today())
 || jsonb_build_object('doctor_arrived', doctor_present(), 'clinic_name', (select name from clinics where id = my_clinic()));
end $function$;

CREATE OR REPLACE FUNCTION public.get_screen_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); begin if not exists (select 1 from profiles where id = auth.uid() and role = 'admin' and active) then raise exception 'للمدير فقط'; end if; insert into screen_keys (clinic_id) values (c) on conflict do nothing; return (select jsonb_build_object('key', key, 'settings', settings) from screen_keys where clinic_id = c); end $function$;

CREATE OR REPLACE FUNCTION public.get_tracking(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; pname text; cname text; qs jsonb; ahead int; urg int;
begin
 if p_token is null or length(p_token) < 32 then return jsonb_build_object('found', false); end if;
 select * into v from visits where tracking_token = p_token;
 if not found then return jsonb_build_object('found', false); end if;
 select full_name into pname from patients where id = v.patient_id;
 select name into cname from clinics where id = v.clinic_id;
 if v.link_closed_at is not null then
 return jsonb_build_object('found', true, 'closed', true,
 'cancelled', v.status = 'cancelled' and v.postponed_to is null,
 'postponed', v.postponed_to is not null, 'postponed_to_date', v.postponed_to_date,
 'patient_name', pname, 'clinic_name', cname,
 'finished', v.status = 'finished',
 'can_review', v.status = 'finished' and not exists (select 1 from visit_reviews where visit_id = v.id),
 'reviewed', exists (select 1 from visit_reviews where visit_id = v.id));
 end if;
 qs := queue_state_c(v.clinic_id, v.visit_date);
 select count(*) into ahead from visits
 where clinic_id = v.clinic_id and visit_date = v.visit_date and sort_key < v.sort_key
 and status in ('waiting','arrived','in_progress');
 select count(*) into urg from visits
 where clinic_id = v.clinic_id and visit_date = v.visit_date and is_urgent and status <> 'cancelled'
 and sort_key < v.sort_key and booked_at > v.booked_at and id <> v.id;
 return jsonb_build_object(
 'found', true, 'closed', false, 'clinic_name', cname, 'patient_name', pname,
 'queue_no', v.queue_no, 'original_queue_no', v.first_queue_no, 'is_urgent', v.is_urgent, 'late', v.late,
 'current_queue', qs -> 'current', 'current_urgent', qs -> 'current_urgent',
 'remaining', case when v.visit_date = clinic_today(v.clinic_id) then ahead end,
 'urgent_before', case when v.visit_date = clinic_today(v.clinic_id) then urg else 0 end,
 'visit_date', v.visit_date, 'visit_type', v.visit_type, 'status', v.status,
 'is_today', v.visit_date = clinic_today(v.clinic_id), 'doctor_arrived', doctor_present(v.clinic_id));
end $function$;

CREATE OR REPLACE FUNCTION public.guard_last_admin()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
 if old.is_owner and auth.uid() is not null and not is_owner() then
 raise exception 'لا يمكن تعديل حساب صاحب النظام';
 end if;
 if old.role = 'admin' and old.active and (new.role <> 'admin' or not new.active) then
 if not exists (select 1 from profiles where role = 'admin' and active and id <> old.id and clinic_id = old.clinic_id) then
 raise exception 'لا يمكن إيقاف أو تغيير آخر مدير في العيادة';
 end if;
 end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 insert into profiles (id, full_name, email, clinic_id)
 values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''), new.email,
 nullif(new.raw_user_meta_data ->> 'clinic_id', '')::uuid);
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.has_perm(p text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select coalesce((select pr.active and (
 pr.role = 'admin'
 or coalesce((pr.permissions ->> p)::boolean, false)
 or (p = 'manage_queue' and exists (select 1 from jsonb_each_text(pr.permissions) e
 where e.key in ('queue_arrive','queue_start_finish','queue_skip','queue_late','queue_restore') and e.value = 'true'))
 or (p = 'manage_payments' and exists (select 1 from jsonb_each_text(pr.permissions) e
 where e.key in ('take_payments','add_charges','use_credit','credit_add') and e.value = 'true')))
 from profiles pr where pr.id = auth.uid()), false) and my_clinic() is not null
$function$;

CREATE OR REPLACE FUNCTION public.init_clinic(p_clinic uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 insert into clinic_settings (clinic_id) values (p_clinic) on conflict do nothing;
 insert into doctor_status (clinic_id) values (p_clinic) on conflict do nothing;
 insert into weekly_schedule (clinic_id, weekday, is_open, start_time, end_time)
 select p_clinic, d, d <> 5, case when d <> 5 then '10:00'::time end, case when d <> 5 then '18:00'::time end
 from generate_series(0, 6) d
 on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select exists (select 1 from profiles where id = auth.uid() and active and role = 'admin') and my_clinic() is not null
$function$;

CREATE OR REPLACE FUNCTION public.is_clinic_open(p_date date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select coalesce(
 (select kind = 'extra_open' from schedule_exceptions where clinic_id = my_clinic() and exc_date = p_date),
 (select is_open from weekly_schedule where clinic_id = my_clinic() and weekday = extract(dow from p_date)::int),
 false)
$function$;

CREATE OR REPLACE FUNCTION public.is_owner()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select coalesce((select active and is_owner from profiles where id = auth.uid()), false)
$function$;

CREATE OR REPLACE FUNCTION public.is_staff()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select exists (select 1 from profiles where id = auth.uid() and active) and my_clinic() is not null
$function$;

CREATE OR REPLACE FUNCTION public.list_reviews(p_limit integer DEFAULT 50, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic();
begin
 perform require_perm('view_reviews');
 return jsonb_build_object(
 'avg', (select round(avg(rating)::numeric, 2) from visit_reviews where clinic_id = c),
 'count', (select count(*) from visit_reviews where clinic_id = c),
 'unread', (select count(*) from visit_reviews where clinic_id = c and not is_read),
 'items', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
 select r.id, r.rating, r.comment, r.is_read, r.created_at, p.full_name as name, v.visit_date
 from visit_reviews r join patients p on p.id = r.patient_id join visits v on v.id = r.visit_id
 where r.clinic_id = c and (p_before is null or r.created_at < p_before)
 order by r.created_at desc limit least(coalesce(p_limit, 50), 200)) x), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.mark_late(p_visit_id uuid)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin perform require_perm('queue_late'); return mark_late_core(p_visit_id); end $function$;

CREATE OR REPLACE FUNCTION public.mark_late_core(p_visit_id uuid)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; c uuid := my_clinic();
begin
 perform require_perm('manage_queue');
 perform pg_advisory_xact_lock(hashtext('queue:' || c::text || clinic_today()::text));
 select * into v from visits where id = p_visit_id and clinic_id = c for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.visit_date <> clinic_today() then raise exception 'هذا الإجراء متاح فقط في يوم الزيارة'; end if;
 if v.is_urgent then raise exception 'الحالة المستعجلة لا تُؤخَّر'; end if;
 if v.status not in ('waiting','arrived') then raise exception 'لا يمكن تأخير هذه الزيارة'; end if;
 update visits set status = 'waiting', arrived_at = null, late = true,
 sort_key = (select max(sort_key) from visits where clinic_id = c and visit_date = v.visit_date) + 1
 where id = p_visit_id returning * into v;
 return v;
end $function$;

CREATE OR REPLACE FUNCTION public.mark_reviews_read()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_perm('view_reviews');
 update visit_reviews set is_read = true where clinic_id = my_clinic() and not is_read;
end $function$;

CREATE OR REPLACE FUNCTION public.move_visit(p_visit_id uuid, p_dir integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); v visits; nb visits; begin perform require_perm('book'); select * into v from visits where id = p_visit_id and clinic_id = c; if not found then raise exception 'الزيارة غير موجودة'; end if; if v.is_urgent or v.status not in ('waiting','arrived') then raise exception 'لا يمكن نقل هذه الزيارة'; end if; perform pg_advisory_xact_lock(hashtext('queue:' || c::text || v.visit_date::text)); if p_dir < 0 then select * into nb from visits where clinic_id = c and visit_date = v.visit_date and status in ('waiting','arrived') and not is_urgent and sort_key < v.sort_key order by sort_key desc limit 1; else select * into nb from visits where clinic_id = c and visit_date = v.visit_date and status in ('waiting','arrived') and not is_urgent and sort_key > v.sort_key order by sort_key asc limit 1; end if; if not found then return; end if; update visits set sort_key = nb.sort_key where id = v.id; update visits set sort_key = v.sort_key where id = nb.id; perform renumber_day_core(c, v.visit_date); end $function$;

CREATE OR REPLACE FUNCTION public.my_clinic()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select case when p.is_owner then coalesce(p.current_clinic_id, p.clinic_id)
 when c.active then p.clinic_id end
 from profiles p left join clinics c on c.id = p.clinic_id
 where p.id = auth.uid() and p.active
$function$;

CREATE OR REPLACE FUNCTION public.my_context()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select jsonb_build_object('clinic_id', c.id, 'clinic_name', c.name, 'doctor_name', c.doctor_name, 'is_owner', is_owner())
 from clinics c where c.id = my_clinic()
$function$;

CREATE OR REPLACE FUNCTION public.next_candidate(p_date date DEFAULT clinic_today())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin perform require_perm('queue_start_finish'); return next_candidate_core(p_date); end $function$;

CREATE OR REPLACE FUNCTION public.next_candidate_core(p_date date DEFAULT clinic_today())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); r record; begin perform require_perm('manage_queue'); if exists (select 1 from visits where clinic_id = c and visit_date = p_date and status = 'in_progress') then raise exception 'يوجد كشف جارٍ حاليًا. أنهِه أولًا'; end if; select v.id, v.queue_no, v.is_urgent, v.status, v.late, p.full_name into r from visits v join patients p on p.id = v.patient_id where v.clinic_id = c and v.visit_date = p_date and v.status = 'arrived' order by v.sort_key limit 1; if not found then raise exception 'لا توجد مريضة حاضرة في الانتظار الآن'; end if; return jsonb_build_object('visit_id', r.id, 'queue_no', r.queue_no, 'is_urgent', r.is_urgent, 'status', r.status, 'late', r.late, 'name', r.full_name); end $function$;

CREATE OR REPLACE FUNCTION public.owner_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_owner();
 return coalesce((select jsonb_agg(jsonb_build_object(
 'id', c.id, 'name', c.name, 'doctor_name', c.doctor_name, 'active', c.active,
 'patients', (select count(*) from patients p where p.clinic_id = c.id),
 'staff', (select count(*) from profiles f where f.clinic_id = c.id and f.active),
 'today_total', (select count(*) from visits v where v.clinic_id = c.id and v.visit_date = clinic_today() and v.status <> 'cancelled'),
 'today_finished', (select count(*) from visits v where v.clinic_id = c.id and v.visit_date = clinic_today() and v.status = 'finished'),
 'today_collected',(clinic_cash(c.id, clinic_today()) ->> 'total')::numeric,
 'doctor_arrived', doctor_present(c.id))
 order by c.created_at) from clinics c), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION public.postpone_visit(p_visit_id uuid, p_new_date date)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic(); v visits; n visits; v_q int; v_key numeric; v_bn int;
begin
 perform require_perm('postpone');
 if p_new_date < clinic_today() then raise exception 'لا يمكن التأجيل إلى تاريخ سابق'; end if;
 if not is_clinic_open(p_new_date) then raise exception 'العيادة مغلقة في اليوم الجديد'; end if;
 perform pg_advisory_xact_lock(hashtext('queue:' || c::text || p_new_date::text));
 select * into v from visits where id = p_visit_id and clinic_id = c for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.status not in ('waiting','arrived','skipped') or v.postponed_to is not null or v.is_urgent then
 raise exception 'لا يمكن تأجيل هذه الزيارة';
 end if;
 if v.visit_date = p_new_date then raise exception 'اختاري يومًا مختلفًا عن يوم الحجز'; end if;
 if exists (select 1 from visits where clinic_id = c and patient_id = v.patient_id and visit_date = p_new_date
 and status in ('waiting','arrived','in_progress')) then
 raise exception 'لدى المريضة حجز قائم في اليوم الجديد';
 end if;
 select coalesce(max(queue_no), 0) + 1, coalesce(max(sort_key), 0) + 1 into v_q, v_key
 from visits where clinic_id = c and visit_date = p_new_date;
 update clinics set next_booking_no = next_booking_no + 1 where id = c returning next_booking_no - 1 into v_bn;
 insert into visits (patient_id, visit_date, visit_type, queue_no, sort_key, fee, admin_notes, pregnancy_status,
 booking_source, booking_no, postponed_from, postponed_from_date, created_by)
 values (v.patient_id, p_new_date, v.visit_type, v_q, v_key, v.fee, v.admin_notes, v.pregnancy_status,
 v.booking_source, v_bn, v.id, v.visit_date, auth.uid())
 returning * into n;
 -- ترحيل الدفعات والتعديلات المالية إلى الحجز الجديد (الأصلية تبقى في السجل كملغاة بسبب الترحيل)
 insert into payments (visit_id, amount, method, paid_at, note, created_by)
 select n.id, amount, method, paid_at, 'مرحّلة من حجز ' || v.booking_no, created_by
 from payments where visit_id = v.id and voided_at is null;
 update payments set voided_at = now(), voided_by = auth.uid(),
 void_reason = 'ترحيل للموعد الجديد (حجز ' || n.booking_no || ')'
 where visit_id = v.id and voided_at is null;
 update visit_adjustments set visit_id = n.id where visit_id = v.id;
 update visits set status = 'cancelled', fee = 0, link_closed_at = now(),
 postponed_to = n.id, postponed_to_date = p_new_date where id = v.id; perform renumber_compact_core(c, v.visit_date);
 select * into n from visits where id = n.id;
 return n;
end $function$;

CREATE OR REPLACE FUNCTION public.queue_state(p_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin perform require_staff(); return queue_state_c(my_clinic(), p_date); end $function$;

CREATE OR REPLACE FUNCTION public.queue_state_c(p_clinic uuid, p_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare ip record; p1 record; p2 record; f_ip boolean; f_p1 boolean; f_p2 boolean; cnt int; cur_no int; cur_u boolean := false; nx_no int; nx_u boolean := false; begin select queue_no, is_urgent into ip from visits where clinic_id = p_clinic and visit_date = p_date and status = 'in_progress' limit 1; f_ip := found; select queue_no, is_urgent into p1 from visits where clinic_id = p_clinic and visit_date = p_date and status = 'arrived' order by sort_key limit 1; f_p1 := found; select queue_no, is_urgent into p2 from visits where clinic_id = p_clinic and visit_date = p_date and status = 'arrived' order by sort_key offset 1 limit 1; f_p2 := found; select count(*) into cnt from visits where clinic_id = p_clinic and visit_date = p_date and status = 'arrived'; if f_ip then cur_no := ip.queue_no; cur_u := ip.is_urgent; if f_p1 then nx_no := p1.queue_no; nx_u := p1.is_urgent; end if; elsif f_p1 then cur_no := p1.queue_no; cur_u := p1.is_urgent; if f_p2 then nx_no := p2.queue_no; nx_u := p2.is_urgent; end if; else select max(queue_no) into cur_no from visits where clinic_id = p_clinic and visit_date = p_date and status = 'finished'; end if; return jsonb_build_object('current', cur_no, 'current_urgent', cur_u, 'next', nx_no, 'next_urgent', nx_u, 'waiting_count', cnt); end $function$;

CREATE OR REPLACE FUNCTION public.record_backup(p_patients integer, p_visits integer, p_payments integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_admin();
 update backup_status set last_backup_at = now(), patients_count = p_patients,
 visits_count = p_visits, payments_count = p_payments where id = 1;
end $function$;

CREATE OR REPLACE FUNCTION public.regen_screen_key()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); k text; begin if not exists (select 1 from profiles where id = auth.uid() and role = 'admin' and active) then raise exception 'للمدير فقط'; end if; k := substr(md5(random()::text || clock_timestamp()::text), 1, 12); update screen_keys set key = k where clinic_id = c; return k; end $function$;

CREATE OR REPLACE FUNCTION public.renumber_compact_core(c uuid, d date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform pg_advisory_xact_lock(hashtext('queue:' || c::text || d::text));
 update visits set queue_no = null where clinic_id = c and visit_date = d and status = 'cancelled' and queue_no is not null;
 with pool as (select id, queue_no, row_number() over (order by queue_no) rn from visits where clinic_id = c and visit_date = d and status in ('waiting','arrived') and not is_urgent),
 taken as (select queue_no from visits where clinic_id = c and visit_date = d and queue_no is not null and not (status in ('waiting','arrived') and not is_urgent)),
 slots as (select s as n, row_number() over (order by s) rn from generate_series(1, (select count(*) from visits where clinic_id = c and visit_date = d) + 1) s where s not in (select queue_no from taken)),
 m as (select p.id, p.queue_no old_q, sl.n new_q from pool p join slots sl on sl.rn = p.rn where p.queue_no <> sl.n)
 update visits set first_queue_no = coalesce(first_queue_no, m.old_q), queue_no = 1000000 + m.new_q from m where visits.id = m.id;
 update visits set queue_no = queue_no - 1000000 where clinic_id = c and visit_date = d and queue_no >= 1000000;
end $function$;

CREATE OR REPLACE FUNCTION public.renumber_day_core(c uuid, d date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ begin with act as (select id, queue_no, row_number() over (order by sort_key) rn from visits where clinic_id = c and visit_date = d and status in ('waiting','arrived') and not is_urgent), nums as (select queue_no, row_number() over (order by queue_no) rn from act), m as (select a.id, n.queue_no new_q from act a join nums n on n.rn = a.rn where a.queue_no <> n.queue_no) update visits set queue_no = (select new_q from m where m.id = visits.id) + 100000 where id in (select id from m); update visits set queue_no = queue_no - 100000 where clinic_id = c and visit_date = d and queue_no >= 100000; end $function$;

CREATE OR REPLACE FUNCTION public.require_admin()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin if not is_admin() then raise exception 'هذه العملية للمدير فقط' using errcode = '42501'; end if; end $function$;

CREATE OR REPLACE FUNCTION public.require_owner()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin if not is_owner() then raise exception 'هذه العملية لصاحب النظام فقط' using errcode = '42501'; end if; end $function$;

CREATE OR REPLACE FUNCTION public.require_perm(p text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not has_perm(p) then raise exception 'ليس لديكِ صلاحية لهذه العملية' using errcode = '42501'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.require_staff()
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin if not is_staff() then raise exception 'غير مصرح لك بهذه العملية' using errcode = '42501'; end if; end $function$;

CREATE OR REPLACE FUNCTION public.screen_state(p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid; t date; cur record; nxt jsonb; ds record; cn text; begin select clinic_id into c from screen_keys where key = p_key; if not found then raise exception 'invalid'; end if; t := clinic_today(c); select queue_no, is_urgent into cur from visits where clinic_id = c and visit_date = t and status = 'in_progress' limit 1; select coalesce(jsonb_agg(jsonb_build_object('n', x.queue_no, 'u', x.is_urgent, 'a', x.status = 'arrived', 'l', x.late) order by x.sort_key), '[]'::jsonb) into nxt from (select queue_no, is_urgent, sort_key, status, late from visits where clinic_id = c and visit_date = t and status = 'arrived' order by sort_key limit 6) x; select * into ds from doctor_status where clinic_id = c limit 1; select name into cn from clinics where id = c; return jsonb_build_object('clinic', cn, 'current', cur.queue_no, 'current_urgent', coalesce(cur.is_urgent, false), 'has_current', cur.queue_no is not null or coalesce(cur.is_urgent,false), 'next', nxt, 'late', (select coalesce(jsonb_agg(queue_no order by sort_key), '[]'::jsonb) from visits where clinic_id = c and visit_date = t and late and status in ('waiting','arrived') and not is_urgent), 'present', (select count(*) from visits where clinic_id = c and visit_date = t and status in ('arrived','in_progress')), 'cfg', (select settings from screen_keys where clinic_id = c), 'absent', (select count(*) from visits where clinic_id = c and visit_date = t and status = 'waiting' and not late and not is_urgent), 'waiting', (select count(*) from visits where clinic_id = c and visit_date = t and status in ('waiting','arrived')), 'doctor_present', coalesce(ds.arrived and ds.status_date = t and ds.work_ended_at is null, false), 'day_ended', coalesce(ds.status_date = t and ds.work_ended_at is not null, false)); end $function$;

CREATE OR REPLACE FUNCTION public.search_patients(p_q text)
 RETURNS SETOF patients
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare q text := trim(coalesce(p_q, '')); digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
begin
 if not (has_perm('book') or has_perm('view_history') or has_perm('edit_patients')) then
 raise exception 'ليس لديكِ صلاحية البحث عن المريضات' using errcode = '42501';
 end if;
 if length(q) < 2 then return; end if;
 return query
 select * from patients
 where clinic_id = my_clinic()
 and (lower(full_name) like '%' || lower(q) || '%'
 or (length(digits) >= 3 and (phone_norm like '%' || digits || '%'
 or regexp_replace(coalesce(phone2, ''), '\D', '', 'g') like '%' || digits || '%'))
 or (digits <> '' and patient_no::text = digits))
 order by full_name limit 30;
end $function$;

CREATE OR REPLACE FUNCTION public.set_doctor_status(p_event text)
 RETURNS doctor_status
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d doctor_status; c uuid := my_clinic();
begin
 perform require_admin();
 if p_event = 'arrived' then
 update doctor_status set arrived = true, status_date = clinic_today(), arrived_at = now(),
 reception_started_at = null, work_ended_at = null, updated_by = auth.uid(), updated_at = now() where clinic_id = c;
 elsif p_event = 'reception_started' then
 update doctor_status set reception_started_at = now(), updated_by = auth.uid(), updated_at = now() where clinic_id = c;
 elsif p_event = 'work_ended' then
 update doctor_status set arrived = false, work_ended_at = now(), updated_by = auth.uid(), updated_at = now() where clinic_id = c;
 elsif p_event = 'not_arrived' then
 update doctor_status set arrived = false, updated_by = auth.uid(), updated_at = now() where clinic_id = c;
 else raise exception 'حدث غير معروف'; end if;
 select * into d from doctor_status where clinic_id = c;
 return d;
end $function$;

CREATE OR REPLACE FUNCTION public.set_pregnancy(p_patient_id uuid, p_status text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_perm('edit_pregnancy');
 if p_status not in ('pregnant','not_pregnant','unknown') then raise exception 'حالة الحمل غير صحيحة'; end if;
 update patients set pregnancy_status = p_status where id = p_patient_id and clinic_id = my_clinic();
 if not found then raise exception 'المريضة غير موجودة'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.set_requested_time(p_visit_id uuid, p_time text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); begin perform require_perm('book'); if coalesce(p_time,'') <> '' and p_time !~ '^[0-9]{1,2}:[0-9]{2}$' then raise exception 'صيغة الوقت غير صحيحة'; end if; update visits set requested_time = nullif(p_time,'') where id = p_visit_id and clinic_id = c; end $function$;

CREATE OR REPLACE FUNCTION public.set_screen_settings(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); r jsonb; begin if not exists (select 1 from profiles where id = auth.uid() and role = 'admin' and active) then raise exception 'للمدير فقط'; end if; update screen_keys set settings = jsonb_build_object('current', coalesce((p->>'current')::boolean, true), 'next', coalesce((p->>'next')::boolean, true), 'present', coalesce((p->>'present')::boolean, true), 'absent', coalesce((p->>'absent')::boolean, true), 'late', coalesce((p->>'late')::boolean, true)) where clinic_id = c returning settings into r; return r; end $function$;

CREATE OR REPLACE FUNCTION public.set_visit_fee(p_visit_id uuid, p_fee numeric)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; ch numeric; paid numeric;
begin
 perform require_perm('edit_fee');
 select * into v from visits where id = p_visit_id and clinic_id = my_clinic() for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 select coalesce(sum(amount), 0) into ch from visit_adjustments where visit_id = p_visit_id and kind = 'charge';
 select a.paid into paid from visit_accounts a where a.visit_id = p_visit_id;
 if p_fee + ch < paid then raise exception 'القيمة أقل من المدفوع فعليًا (%)', paid; end if;
 update visits set fee = p_fee where id = p_visit_id returning * into v;
 return v;
end $function$;

CREATE OR REPLACE FUNCTION public.set_visit_status(p_visit_id uuid, p_new visit_status)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_perm(case p_new::text
 when 'arrived' then 'queue_arrive' when 'in_progress' then 'queue_start_finish' when 'finished' then 'queue_start_finish'
 when 'skipped' then 'queue_skip' when 'waiting' then 'queue_restore' else 'cancel_visits' end);
 return set_visit_status_core(p_visit_id, p_new);
end $function$;

CREATE OR REPLACE FUNCTION public.set_visit_status_core(p_visit_id uuid, p_new visit_status)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; ok boolean; ka numeric; kb numeric; nk numeric; nq int; c uuid := my_clinic();
begin
 if p_new = 'cancelled' then perform require_perm('cancel_visits'); else perform require_perm('manage_queue'); end if;
 select * into v from visits where id = p_visit_id and clinic_id = my_clinic() for update;
 if not found then raise exception 'Ø§ÙØ²ÙØ§Ø±Ø© ØºÙØ± ÙÙØ¬ÙØ¯Ø©'; end if;
 if v.postponed_to is not null then raise exception 'ÙØ°Ø§ Ø§ÙØ­Ø¬Ø² ØªÙ ØªØ£Ø¬ÙÙÙ ÙÙÙØ¹Ø¯ Ø¢Ø®Ø± ÙÙØ§ ÙÙÙÙ ØªØºÙÙØ± Ø­Ø§ÙØªÙ'; end if;
 ok := case p_new when 'arrived' then v.status = 'waiting' when 'in_progress' then v.status = 'arrived' when 'finished' then v.status = 'in_progress' when 'skipped' then v.status in ('waiting','arrived') when 'cancelled' then v.status in ('waiting','arrived','skipped') when 'waiting' then v.status in ('arrived','skipped') else false end;
 if not ok then raise exception 'ÙØ§ ÙÙÙÙ ØªØºÙÙØ± Ø§ÙØ­Ø§ÙØ© ÙÙ % Ø¥ÙÙ %', v.status, p_new; end if;
 if p_new in ('arrived','in_progress','finished','waiting') and v.visit_date <> clinic_today() then raise exception 'ÙØ°Ø§ Ø§ÙØ¥Ø¬Ø±Ø§Ø¡ ÙØªØ§Ø­ ÙÙØ· ÙÙ ÙÙÙ Ø§ÙØ²ÙØ§Ø±Ø©'; end if;
 if p_new = 'waiting' and v.status = 'cancelled' and v.queue_no is null and not v.is_urgent then perform pg_advisory_xact_lock(hashtext('queue:' || c::text || v.visit_date::text)); select coalesce(max(queue_no), 0) + 1, coalesce(max(sort_key), 0) + 1 into nq, nk from visits where clinic_id = c and visit_date = v.visit_date; end if;
 begin
 update visits set status = p_new, queue_no = coalesce(nq, queue_no), late = case when p_new in ('arrived','in_progress','cancelled') then false else late end, sort_key = coalesce(nk, sort_key), arrived_at = case p_new when 'arrived' then now() when 'waiting' then null else arrived_at end, started_at = case p_new when 'in_progress' then now() when 'waiting' then null else started_at end, finished_at = case p_new when 'finished' then now() else finished_at end, link_closed_at = case when p_new in ('finished','cancelled') then now() when p_new = 'waiting' then null else link_closed_at end where id = p_visit_id returning * into v;
 exception when unique_violation then raise exception 'ÙÙØ¬Ø¯ ÙØ´Ù Ø¬Ø§Ø±Ù Ø­Ø§ÙÙÙØ§. Ø£ÙÙÙÙ Ø£ÙÙÙØ§ Ø«Ù Ø§Ø¨Ø¯Ø£ Ø§ÙÙØ´Ù Ø§ÙØªØ§ÙÙ'; end;
 if p_new = 'cancelled' then perform renumber_compact_core(c, v.visit_date); select * into v from visits where id = p_visit_id; end if;
 return v;
end $function$;

CREATE OR REPLACE FUNCTION public.set_visit_type(p_visit_id uuid, p_type visit_type)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c uuid := my_clinic(); v visits; s clinic_settings; oldf numeric; newf numeric; ch numeric; paid numeric; nfee numeric;
begin
 perform require_perm('book');
 select * into v from visits where id = p_visit_id and clinic_id = c for update;
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.is_urgent then raise exception 'لا يمكن تغيير نوع الكشف المستعجل'; end if;
 if v.status not in ('waiting','arrived','skipped') then raise exception 'لا يمكن تغيير النوع بعد بدء الكشف أو إلغاء الحجز'; end if;
 if v.visit_type = p_type then return jsonb_build_object('changed', false); end if;
 select * into s from clinic_settings where clinic_id = c;
 oldf := case v.visit_type when 'exam' then s.exam_fee else s.consult_fee end;
 newf := case p_type when 'exam' then s.exam_fee else s.consult_fee end;
 nfee := case when v.fee = coalesce(oldf, v.fee) then coalesce(newf, v.fee) else v.fee end;
 update visits set visit_type = p_type, fee = nfee where id = p_visit_id;
 select coalesce(sum(amount), 0) into ch from visit_adjustments where visit_id = p_visit_id and kind = 'charge';
 select coalesce(a.paid, 0) into paid from visit_accounts a where a.visit_id = p_visit_id;
 return jsonb_build_object('changed', true, 'old_fee', v.fee, 'new_fee', nfee, 'paid', coalesce(paid,0), 'overpaid', greatest(coalesce(paid,0) - (nfee + ch), 0));
end $function$;

CREATE OR REPLACE FUNCTION public.sort_day_by_time(p_date date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ declare c uuid := my_clinic(); d date := p_date; begin perform require_perm('book'); perform pg_advisory_xact_lock(hashtext('queue:' || c::text || d::text)); with act as (select id, row_number() over (order by (requested_time is null), (case when requested_time ~ '^[0-9]{1,2}:[0-9]{2}$' then requested_time::time end), booking_no) rn from visits where clinic_id = c and visit_date = d and status in ('waiting','arrived') and not is_urgent), keys as (select sort_key, row_number() over (order by sort_key) rn from visits where clinic_id = c and visit_date = d and status in ('waiting','arrived') and not is_urgent) update visits set sort_key = (select k.sort_key from keys k join act a on a.rn = k.rn where a.id = visits.id) where id in (select id from act); perform renumber_day_core(c, d); end $function$;

CREATE OR REPLACE FUNCTION public.start_visit(p_visit_id uuid)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin perform require_perm('queue_start_finish'); return start_visit_core(p_visit_id); end $function$;

CREATE OR REPLACE FUNCTION public.start_visit_core(p_visit_id uuid)
 RETURNS visits
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits;
begin
 perform require_perm('manage_queue');
 select * into v from visits where id = p_visit_id and clinic_id = my_clinic();
 if not found then raise exception 'الزيارة غير موجودة'; end if;
 if v.status = 'waiting' then perform set_visit_status(p_visit_id, 'arrived'); end if;
 return set_visit_status(p_visit_id, 'in_progress');
end $function$;

CREATE OR REPLACE FUNCTION public.submit_review(p_token text, p_rating integer, p_comment text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v visits; cm text := nullif(trim(coalesce(p_comment, '')), '');
begin
 if p_token is null or length(p_token) < 32 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
 if p_rating is null or p_rating < 1 or p_rating > 5 then return jsonb_build_object('ok', false, 'error', 'rating'); end if;
 if cm is not null and length(cm) > 1000 then cm := left(cm, 1000); end if;
 select * into v from visits where tracking_token = p_token;
 if not found or v.status <> 'finished' then return jsonb_build_object('ok', false, 'error', 'not_allowed'); end if;
 insert into visit_reviews (clinic_id, visit_id, patient_id, rating, comment)
 values (v.clinic_id, v.id, v.patient_id, p_rating, cm)
 on conflict (visit_id) do nothing;
 if not found then return jsonb_build_object('ok', false, 'error', 'already'); end if;
 return jsonb_build_object('ok', true);
end $function$;

CREATE OR REPLACE FUNCTION public.switch_clinic(p_clinic uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_owner();
 if not exists (select 1 from clinics where id = p_clinic) then raise exception 'العيادة غير موجودة'; end if;
 update profiles set current_clinic_id = p_clinic where id = auth.uid();
 return my_context();
end $function$;

CREATE OR REPLACE FUNCTION public.touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$ begin new.updated_at := now(); return new; end $function$;

CREATE OR REPLACE FUNCTION public.unread_reviews()
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if not has_perm('view_reviews') then return 0; end if;
 return (select count(*)::int from visit_reviews where clinic_id = my_clinic() and not is_read);
end $function$;

CREATE OR REPLACE FUNCTION public.update_clinic(p_id uuid, p_name text, p_doctor text, p_active boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform require_owner();
 if coalesce(trim(p_name), '') = '' then raise exception 'اسم العيادة مطلوب'; end if;
 update clinics set name = trim(p_name), doctor_name = nullif(trim(coalesce(p_doctor, '')), ''), active = p_active where id = p_id;
end $function$;

CREATE OR REPLACE FUNCTION public.void_payment(p_payment_id uuid, p_reason text)
 RETURNS payments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare p payments; v visits;
begin
 perform require_admin();
 if coalesce(trim(p_reason), '') = '' then raise exception 'سبب الإلغاء مطلوب'; end if;
 update payments set voided_at = now(), voided_by = auth.uid(), void_reason = trim(p_reason)
 where id = p_payment_id and clinic_id = my_clinic() and voided_at is null returning * into p;
 if not found then raise exception 'الدفعة غير موجودة أو ملغاة من قبل'; end if;
 if p.method::text = 'credit' then
 select * into v from visits where id = p.visit_id;
 insert into credit_ledger (patient_id, visit_id, amount, kind, reason, created_by)
 values (v.patient_id, p.visit_id, p.amount, 'void_return', 'إلغاء دفعة من الرصيد', auth.uid());
 end if;
 return p;
end $function$;

CREATE OR REPLACE FUNCTION public.withdraw_credit(p_patient_id uuid, p_amount numeric, p_method pay_method, p_reason text)
 RETURNS credit_ledger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare bal numeric; r credit_ledger;
begin
 perform require_perm('manage_refunds');
 if p_amount is null or p_amount <= 0 then raise exception 'المبلغ يجب أن يكون أكبر من صفر'; end if;
 if coalesce(trim(p_reason), '') = '' then raise exception 'السبب مطلوب'; end if;
 if p_method::text = 'credit' then raise exception 'اختاري طريقة صرف صحيحة'; end if;
 if not exists (select 1 from patients where id = p_patient_id and clinic_id = my_clinic()) then
 raise exception 'المريضة غير موجودة';
 end if;
 perform pg_advisory_xact_lock(hashtext('credit:' || p_patient_id::text));
 select coalesce(sum(amount), 0) into bal from credit_ledger where patient_id = p_patient_id;
 if p_amount > bal then raise exception 'المبلغ أكبر من رصيد المريضة (%)', bal; end if;
 insert into credit_ledger (patient_id, amount, kind, method, reason, created_by)
 values (p_patient_id, -p_amount, 'withdraw', p_method, trim(p_reason), auth.uid()) returning * into r;
 return r;
end $function$;

-- ============================================================================
-- 6ب) القيم الافتراضية المرتبطة بالدوال
-- ============================================================================
-- لازم تتضبط بعد إنشاء الدوال.
ALTER TABLE public.credit_ledger ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.doctor_status ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.patients ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.payments ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.schedule_exceptions ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.visit_adjustments ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.visits ALTER COLUMN clinic_id SET DEFAULT my_clinic();
ALTER TABLE public.weekly_schedule ALTER COLUMN clinic_id SET DEFAULT my_clinic();

-- ============================================================================
-- 7) الـTriggers
-- ============================================================================
CREATE TRIGGER reviews_no_delete BEFORE DELETE ON public.visit_reviews FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER reviews_no_truncate BEFORE TRUNCATE ON public.visit_reviews FOR EACH STATEMENT EXECUTE FUNCTION block_changes();
CREATE TRIGGER payments_audit AFTER INSERT OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER payments_no_delete BEFORE DELETE ON public.payments FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER weekly_schedule_audit AFTER INSERT OR UPDATE ON public.weekly_schedule FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER schedule_exceptions_audit AFTER INSERT OR UPDATE ON public.schedule_exceptions FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER audit_no_update BEFORE DELETE OR UPDATE ON public.audit_log FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER doctor_status_audit AFTER INSERT OR UPDATE ON public.doctor_status FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER visits_audit AFTER INSERT OR UPDATE ON public.visits FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER visits_no_delete BEFORE DELETE ON public.visits FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER visits_touch BEFORE UPDATE ON public.visits FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER patients_audit AFTER INSERT OR UPDATE ON public.patients FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER patients_no_delete BEFORE DELETE ON public.patients FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER patients_touch BEFORE UPDATE ON public.patients FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER profiles_audit AFTER INSERT OR UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER profiles_guard BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION guard_last_admin();
CREATE TRIGGER clinics_audit AFTER INSERT OR UPDATE ON public.clinics FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER clinics_no_delete BEFORE DELETE ON public.clinics FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER clinic_settings_audit AFTER INSERT OR UPDATE ON public.clinic_settings FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER clinic_settings_touch BEFORE UPDATE ON public.clinic_settings FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER adj_no_delete BEFORE DELETE ON public.visit_adjustments FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER adj_no_truncate BEFORE TRUNCATE ON public.visit_adjustments FOR EACH STATEMENT EXECUTE FUNCTION block_changes();
CREATE TRIGGER visit_adjustments_audit AFTER INSERT OR UPDATE ON public.visit_adjustments FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER credit_ledger_audit AFTER INSERT OR UPDATE ON public.credit_ledger FOR EACH ROW EXECUTE FUNCTION audit_row();
CREATE TRIGGER credit_no_delete BEFORE DELETE ON public.credit_ledger FOR EACH ROW EXECUTE FUNCTION block_changes();
CREATE TRIGGER credit_no_trunc BEFORE TRUNCATE ON public.credit_ledger FOR EACH STATEMENT EXECUTE FUNCTION block_changes();
CREATE TRIGGER credit_no_update BEFORE UPDATE ON public.credit_ledger FOR EACH ROW EXECUTE FUNCTION block_changes();

-- ============================================================================
-- 8) تفعيل RLS
-- ============================================================================
ALTER TABLE public.visit_reviews ENABLE ROW LEVEL SECURITY; ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY; ALTER TABLE public.weekly_schedule ENABLE ROW LEVEL SECURITY; ALTER TABLE public.schedule_exceptions ENABLE ROW LEVEL SECURITY; ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY; ALTER TABLE public.doctor_status ENABLE ROW LEVEL SECURITY; ALTER TABLE public.visits ENABLE ROW LEVEL SECURITY; ALTER TABLE public.backup_status ENABLE ROW LEVEL SECURITY; ALTER TABLE public.patients ENABLE ROW LEVEL SECURITY; ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY; ALTER TABLE public.clinics ENABLE ROW LEVEL SECURITY; ALTER TABLE public.clinic_settings ENABLE ROW LEVEL SECURITY; ALTER TABLE public.visit_adjustments ENABLE ROW LEVEL SECURITY; ALTER TABLE public.credit_ledger ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- 9) السياسات
-- ============================================================================
CREATE POLICY reviews_read ON public.visit_reviews FOR SELECT TO public USING ((has_perm('view_reviews'::text) AND (clinic_id = my_clinic())));
CREATE POLICY payments_read ON public.payments FOR SELECT TO public USING (((has_perm('manage_payments'::text) OR has_perm('view_money'::text)) AND (clinic_id = my_clinic())));
CREATE POLICY sched_read ON public.weekly_schedule FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY sched_write ON public.weekly_schedule FOR UPDATE TO public USING ((is_admin() AND (clinic_id = my_clinic()))) WITH CHECK ((is_admin() AND (clinic_id = my_clinic())));
CREATE POLICY exc_read ON public.schedule_exceptions FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY exc_write ON public.schedule_exceptions FOR ALL TO public USING ((is_admin() AND (clinic_id = my_clinic()))) WITH CHECK ((is_admin() AND (clinic_id = my_clinic())));
CREATE POLICY audit_read ON public.audit_log FOR SELECT TO public USING ((is_admin() AND (clinic_id = my_clinic())));
CREATE POLICY doctor_read ON public.doctor_status FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY visits_read ON public.visits FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY backup_read ON public.backup_status FOR SELECT TO public USING (is_admin());
CREATE POLICY patients_read ON public.patients FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY patients_update ON public.patients FOR UPDATE TO public USING ((has_perm('edit_patients'::text) AND (clinic_id = my_clinic()))) WITH CHECK ((has_perm('edit_patients'::text) AND (clinic_id = my_clinic())));
CREATE POLICY profiles_admin ON public.profiles FOR UPDATE TO public USING ((is_admin() AND (clinic_id = my_clinic()))) WITH CHECK ((is_admin() AND (clinic_id = my_clinic())));
CREATE POLICY profiles_read ON public.profiles FOR SELECT TO public USING (((id = auth.uid()) OR (is_admin() AND (clinic_id = my_clinic()))));
CREATE POLICY clinics_read ON public.clinics FOR SELECT TO public USING ((is_owner() OR (id = my_clinic())));
CREATE POLICY settings_read ON public.clinic_settings FOR SELECT TO public USING ((is_staff() AND (clinic_id = my_clinic())));
CREATE POLICY settings_write ON public.clinic_settings FOR UPDATE TO public USING ((is_admin() AND (clinic_id = my_clinic()))) WITH CHECK ((is_admin() AND (clinic_id = my_clinic())));
CREATE POLICY adj_read ON public.visit_adjustments FOR SELECT TO public USING (((has_perm('manage_payments'::text) OR has_perm('view_money'::text)) AND (clinic_id = my_clinic())));
CREATE POLICY credit_read ON public.credit_ledger FOR SELECT TO public USING (((has_perm('manage_payments'::text) OR has_perm('view_money'::text)) AND (clinic_id = my_clinic())));

-- ============================================================================
-- 10) صلاحيات الجداول (GRANT)
-- ============================================================================
-- دي الحالة الفعلية للصلاحيات. راجع 8.2 و8.3 في ملف التسليم بخصوص anon.
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.audit_log TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.backup_status TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.clinic_settings TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.clinics TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.credit_ledger TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.doctor_status TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.patients TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.payments TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.profiles TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.schedule_exceptions TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.visit_accounts TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.visit_adjustments TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.visit_reviews TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.visits TO anon;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.weekly_schedule TO anon;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.audit_log TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.backup_status TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.clinic_settings TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.clinics TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.credit_ledger TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.doctor_status TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.patients TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.payments TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.profiles TO authenticated;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.schedule_exceptions TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.visit_accounts TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.visit_adjustments TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE ON public.visit_reviews TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.visits TO authenticated;
GRANT REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.weekly_schedule TO authenticated;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.audit_log TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.backup_status TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.clinic_settings TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.clinics TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.credit_ledger TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.doctor_status TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.patients TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.payments TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.profiles TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.schedule_exceptions TO service_role;
GRANT REFERENCES, TRIGGER, TRUNCATE ON public.screen_keys TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.visit_accounts TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.visit_adjustments TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.visit_reviews TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.visits TO service_role;
GRANT DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON public.weekly_schedule TO service_role;

-- ============================================================================
-- 11) دوال ممنوحة لـanon
-- ============================================================================
-- الحالة وقت توليد الملف (2026-12-23): الدوال التالية كانت ممنوحة لدور anon
-- (يعني قابلة للاستدعاء من غير تسجيل دخول، عبر PostgREST):
--   clinic_today
--   get_tracking
--   screen_state
--   submit_review
--   set_visit_type
--   renumber_compact_core
--
-- المفتوحة عن قصد (بتخدم صفحة متابعة المريضة وشاشة الانتظار):
--   get_tracking, screen_state, submit_review, clinic_today
-- set_visit_type محمية داخليًا بـrequire_perm فبترفض anon.
-- renumber_compact_core كانت ثغرة: مفيش جواها فحص صلاحية (راجع 8.2 في ملف التسليم).

-- ============================================================================
-- 12) كيف نُولد الملف
-- ============================================================================
-- 1) الأنواع:  pg_type join pg_enum
-- 2) الجداول: pg_class + pg_attribute + pg_attrdef (format_type / pg_get_expr)
-- 3) القيود:  select pg_get_constraintdef(oid) from pg_constraint where connamespace='public'::regnamespace;
-- 4) الفهارس: select indexdef from pg_indexes where schemaname='public';
-- 5) الـview:  select viewname, definition from pg_views where schemaname='public';
-- 6) الدوال:  select pg_get_functiondef(oid) from pg_proc where pronamespace='public'::regnamespace;
-- 7) الـtriggers: select pg_get_triggerdef(oid) from pg_trigger where not tgisinternal;
-- 8) السياسات: select * from pg_policies where schemaname='public';
-- 9) الصلاحيات: information_schema.role_table_grants + has_function_privilege(...)
