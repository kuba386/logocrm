export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  public: {
    Tables: {
      ai_jobs: {
        Row: {
          attempts: number
          center_id: string
          event_id: number
          finished_at: string | null
          last_error: string | null
          started_at: string
          status: string
        }
        Insert: {
          attempts?: number
          center_id: string
          event_id: number
          finished_at?: string | null
          last_error?: string | null
          started_at?: string
          status?: string
        }
        Update: {
          attempts?: number
          center_id?: string
          event_id?: number
          finished_at?: string | null
          last_error?: string | null
          started_at?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "ai_jobs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "ai_jobs_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: true
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      ai_usage: {
        Row: {
          center_id: string
          cost_tiyin: number
          created_at: string
          event_id: number | null
          id: string
          kind: string
          model: string | null
          rate_note: string | null
          tokens_in: number
          tokens_out: number
        }
        Insert: {
          center_id: string
          cost_tiyin?: number
          created_at?: string
          event_id?: number | null
          id?: string
          kind: string
          model?: string | null
          rate_note?: string | null
          tokens_in?: number
          tokens_out?: number
        }
        Update: {
          center_id?: string
          cost_tiyin?: number
          created_at?: string
          event_id?: number | null
          id?: string
          kind?: string
          model?: string | null
          rate_note?: string | null
          tokens_in?: number
          tokens_out?: number
        }
        Relationships: [
          {
            foreignKeyName: "ai_usage_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "ai_usage_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      app_modules: {
        Row: {
          code: string
          sellable: boolean
          sort: number
          title: string
        }
        Insert: {
          code: string
          sellable?: boolean
          sort?: number
          title: string
        }
        Update: {
          code?: string
          sellable?: boolean
          sort?: number
          title?: string
        }
        Relationships: []
      }
      assistant_requests: {
        Row: {
          center_id: string
          created_by: string | null
          error: string | null
          finished_at: string | null
          id: string
          intent: string | null
          started_at: string
          status: string
          usage_id: string | null
        }
        Insert: {
          center_id: string
          created_by?: string | null
          error?: string | null
          finished_at?: string | null
          id?: string
          intent?: string | null
          started_at?: string
          status?: string
          usage_id?: string | null
        }
        Update: {
          center_id?: string
          created_by?: string | null
          error?: string | null
          finished_at?: string | null
          id?: string
          intent?: string | null
          started_at?: string
          status?: string
          usage_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "assistant_requests_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "assistant_requests_usage_id_fkey"
            columns: ["usage_id"]
            isOneToOne: false
            referencedRelation: "ai_usage"
            referencedColumns: ["id"]
          },
        ]
      }
      attendance: {
        Row: {
          center_id: string
          comment: string | null
          counts_absence: boolean
          created_at: string
          deducted: boolean
          fee_cancel_reason: string | null
          fee_cancelled_at: string | null
          fee_cancelled_by: string | null
          fee_tiyin: number
          id: string
          is_present: boolean
          lesson_id: string
          makeup_credit_id: string | null
          marked_at: string
          marked_by: string | null
          paid_teacher_id: string
          pays_teacher: boolean
          price_tiyin: number
          status_id: string
          student_id: string
          subscription_id: string | null
          updated_at: string
        }
        Insert: {
          center_id?: string
          comment?: string | null
          counts_absence?: boolean
          created_at?: string
          deducted?: boolean
          fee_cancel_reason?: string | null
          fee_cancelled_at?: string | null
          fee_cancelled_by?: string | null
          fee_tiyin?: number
          id?: string
          is_present?: boolean
          lesson_id: string
          makeup_credit_id?: string | null
          marked_at?: string
          marked_by?: string | null
          paid_teacher_id: string
          pays_teacher: boolean
          price_tiyin?: number
          status_id: string
          student_id: string
          subscription_id?: string | null
          updated_at?: string
        }
        Update: {
          center_id?: string
          comment?: string | null
          counts_absence?: boolean
          created_at?: string
          deducted?: boolean
          fee_cancel_reason?: string | null
          fee_cancelled_at?: string | null
          fee_cancelled_by?: string | null
          fee_tiyin?: number
          id?: string
          is_present?: boolean
          lesson_id?: string
          makeup_credit_id?: string | null
          marked_at?: string
          marked_by?: string | null
          paid_teacher_id?: string
          pays_teacher?: boolean
          price_tiyin?: number
          status_id?: string
          student_id?: string
          subscription_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "attendance_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "attendance_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_makeup_credit_fk"
            columns: ["makeup_credit_id", "center_id"]
            isOneToOne: false
            referencedRelation: "makeup_credits"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_paid_teacher_fk"
            columns: ["paid_teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_status_fk"
            columns: ["status_id", "center_id"]
            isOneToOne: false
            referencedRelation: "attendance_statuses"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "attendance_subscription_fk"
            columns: ["subscription_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      attendance_statuses: {
        Row: {
          center_id: string
          code: string
          color: string
          counts_absence: boolean
          created_at: string
          created_by: string | null
          deducts_lesson: boolean
          deleted_at: string | null
          fee_percent: number | null
          grants_makeup: boolean
          id: string
          is_default: boolean
          is_present: boolean
          name: string
          notify_parent: boolean
          pays_teacher: boolean
          sort: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          code: string
          color?: string
          counts_absence?: boolean
          created_at?: string
          created_by?: string | null
          deducts_lesson?: boolean
          deleted_at?: string | null
          fee_percent?: number | null
          grants_makeup?: boolean
          id?: string
          is_default?: boolean
          is_present?: boolean
          name: string
          notify_parent?: boolean
          pays_teacher?: boolean
          sort?: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          code?: string
          color?: string
          counts_absence?: boolean
          created_at?: string
          created_by?: string | null
          deducts_lesson?: boolean
          deleted_at?: string | null
          fee_percent?: number | null
          grants_makeup?: boolean
          id?: string
          is_default?: boolean
          is_present?: boolean
          name?: string
          notify_parent?: boolean
          pays_teacher?: boolean
          sort?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "attendance_statuses_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      audit_log: {
        Row: {
          action: string
          at: string
          center_id: string | null
          id: number
          new_data: Json | null
          old_data: Json | null
          row_id: string | null
          table_name: string
          user_id: string | null
        }
        Insert: {
          action: string
          at?: string
          center_id?: string | null
          id?: number
          new_data?: Json | null
          old_data?: Json | null
          row_id?: string | null
          table_name: string
          user_id?: string | null
        }
        Update: {
          action?: string
          at?: string
          center_id?: string | null
          id?: number
          new_data?: Json | null
          old_data?: Json | null
          row_id?: string | null
          table_name?: string
          user_id?: string | null
        }
        Relationships: []
      }
      booking_modes: {
        Row: {
          code: string
          sort: number
          title: string
        }
        Insert: {
          code: string
          sort?: number
          title: string
        }
        Update: {
          code?: string
          sort?: number
          title?: string
        }
        Relationships: []
      }
      booking_requests: {
        Row: {
          center_id: string
          child_name: string
          converted_lesson_id: string | null
          converted_student_id: string | null
          created_at: string
          decided_at: string | null
          decided_by: string | null
          decline_reason: string | null
          deleted_at: string | null
          ends_at: string
          id: string
          parent_name: string
          parent_phone: string
          service_id: string
          starts_at: string
          status: string
          teacher_id: string
          updated_at: string
        }
        Insert: {
          center_id: string
          child_name: string
          converted_lesson_id?: string | null
          converted_student_id?: string | null
          created_at?: string
          decided_at?: string | null
          decided_by?: string | null
          decline_reason?: string | null
          deleted_at?: string | null
          ends_at: string
          id?: string
          parent_name: string
          parent_phone: string
          service_id: string
          starts_at: string
          status?: string
          teacher_id: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          child_name?: string
          converted_lesson_id?: string | null
          converted_student_id?: string | null
          created_at?: string
          decided_at?: string | null
          decided_by?: string | null
          decline_reason?: string | null
          deleted_at?: string | null
          ends_at?: string
          id?: string
          parent_name?: string
          parent_phone?: string
          service_id?: string
          starts_at?: string
          status?: string
          teacher_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "booking_requests_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "booking_requests_converted_lesson_id_fkey"
            columns: ["converted_lesson_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "booking_requests_converted_student_id_fkey"
            columns: ["converted_student_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "booking_requests_converted_student_id_fkey"
            columns: ["converted_student_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "booking_requests_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "booking_requests_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      bot_accounts: {
        Row: {
          created_at: string
          tg_name: string | null
          user_id: string
        }
        Insert: {
          created_at?: string
          tg_name?: string | null
          user_id: string
        }
        Update: {
          created_at?: string
          tg_name?: string | null
          user_id?: string
        }
        Relationships: []
      }
      bot_pending_actions: {
        Row: {
          center_id: string
          chat_id: number
          consumed_at: string | null
          created_at: string
          expires_at: string
          id: string
          kind: string
          lesson_id: string
          prompt_message_id: number | null
          student_id: string | null
          user_id: string
        }
        Insert: {
          center_id: string
          chat_id: number
          consumed_at?: string | null
          created_at?: string
          expires_at: string
          id?: string
          kind: string
          lesson_id: string
          prompt_message_id?: number | null
          student_id?: string | null
          user_id: string
        }
        Update: {
          center_id?: string
          chat_id?: number
          consumed_at?: string | null
          created_at?: string
          expires_at?: string
          id?: string
          kind?: string
          lesson_id?: string
          prompt_message_id?: number | null
          student_id?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "bot_pending_actions_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "bot_pending_actions_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "bot_pending_actions_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "bot_pending_actions_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      cash_counts: {
        Row: {
          cancel_reason: string | null
          cancelled_at: string | null
          cancelled_by: string | null
          center_id: string
          comment: string | null
          count_key: string
          counted_at: string
          counted_on: string
          counted_tiyin: number
          created_at: string
          created_by: string | null
          expected_tiyin: number
          id: string
          source_id: string
          updated_at: string
        }
        Insert: {
          cancel_reason?: string | null
          cancelled_at?: string | null
          cancelled_by?: string | null
          center_id?: string
          comment?: string | null
          count_key: string
          counted_at: string
          counted_on: string
          counted_tiyin: number
          created_at?: string
          created_by?: string | null
          expected_tiyin: number
          id?: string
          source_id: string
          updated_at?: string
        }
        Update: {
          cancel_reason?: string | null
          cancelled_at?: string | null
          cancelled_by?: string | null
          center_id?: string
          comment?: string | null
          count_key?: string
          counted_at?: string
          counted_on?: string
          counted_tiyin?: number
          created_at?: string
          created_by?: string | null
          expected_tiyin?: number
          id?: string
          source_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cash_counts_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cash_counts_source_fk"
            columns: ["source_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payment_sources"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      cash_transfers: {
        Row: {
          amount_tiyin: number
          center_id: string
          comment: string | null
          created_at: string
          created_by: string | null
          from_source_id: string
          id: string
          to_source_id: string
          transfer_key: string
          transferred_at: string
          updated_at: string
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          comment?: string | null
          created_at?: string
          created_by?: string | null
          from_source_id: string
          id?: string
          to_source_id: string
          transfer_key: string
          transferred_at: string
          updated_at?: string
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          comment?: string | null
          created_at?: string
          created_by?: string | null
          from_source_id?: string
          id?: string
          to_source_id?: string
          transfer_key?: string
          transferred_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cash_transfers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cash_transfers_from_fk"
            columns: ["from_source_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payment_sources"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "cash_transfers_to_fk"
            columns: ["to_source_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payment_sources"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      center_digest_runs: {
        Row: {
          center_id: string
          digest_on: string
          sent_at: string
        }
        Insert: {
          center_id: string
          digest_on: string
          sent_at?: string
        }
        Update: {
          center_id?: string
          digest_on?: string
          sent_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "center_digest_runs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      center_kind_modules: {
        Row: {
          kind_code: string
          module_code: string
        }
        Insert: {
          kind_code: string
          module_code: string
        }
        Update: {
          kind_code?: string
          module_code?: string
        }
        Relationships: [
          {
            foreignKeyName: "center_kind_modules_kind_code_fkey"
            columns: ["kind_code"]
            isOneToOne: false
            referencedRelation: "center_kinds"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "center_kind_modules_module_code_fkey"
            columns: ["module_code"]
            isOneToOne: false
            referencedRelation: "app_modules"
            referencedColumns: ["code"]
          },
        ]
      }
      center_kinds: {
        Row: {
          code: string
          sort: number
          title: string
        }
        Insert: {
          code: string
          sort?: number
          title: string
        }
        Update: {
          code?: string
          sort?: number
          title?: string
        }
        Relationships: []
      }
      center_module_overrides: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          mode: string
          module_code: string
          revoked_at: string | null
          revoked_by: string | null
          until: string | null
        }
        Insert: {
          center_id: string
          created_at?: string
          created_by?: string | null
          id?: string
          mode: string
          module_code: string
          revoked_at?: string | null
          revoked_by?: string | null
          until?: string | null
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          mode?: string
          module_code?: string
          revoked_at?: string | null
          revoked_by?: string | null
          until?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "center_module_overrides_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "center_module_overrides_module_code_fkey"
            columns: ["module_code"]
            isOneToOne: false
            referencedRelation: "app_modules"
            referencedColumns: ["code"]
          },
        ]
      }
      center_modules: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          disabled_at: string | null
          disabled_by: string | null
          id: string
          module_code: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          disabled_at?: string | null
          disabled_by?: string | null
          id?: string
          module_code: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          disabled_at?: string | null
          disabled_by?: string | null
          id?: string
          module_code?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "center_modules_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "center_modules_module_code_fkey"
            columns: ["module_code"]
            isOneToOne: false
            referencedRelation: "app_modules"
            referencedColumns: ["code"]
          },
        ]
      }
      centers: {
        Row: {
          created_at: string
          deleted_at: string | null
          deletion_source: string | null
          id: string
          kind: string
          name: string
          plan: string
          settings: Json
          slug: string
          subscription_until: string | null
          trial_ends_at: string | null
          updated_at: string
        }
        Insert: {
          created_at?: string
          deleted_at?: string | null
          deletion_source?: string | null
          id?: string
          kind?: string
          name: string
          plan?: string
          settings?: Json
          slug: string
          subscription_until?: string | null
          trial_ends_at?: string | null
          updated_at?: string
        }
        Update: {
          created_at?: string
          deleted_at?: string | null
          deletion_source?: string | null
          id?: string
          kind?: string
          name?: string
          plan?: string
          settings?: Json
          slug?: string
          subscription_until?: string | null
          trial_ends_at?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "centers_kind_fkey"
            columns: ["kind"]
            isOneToOne: false
            referencedRelation: "center_kinds"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "centers_plan_fk"
            columns: ["plan"]
            isOneToOne: false
            referencedRelation: "plans"
            referencedColumns: ["code"]
          },
        ]
      }
      clinical_forms: {
        Row: {
          code: string
          is_active: boolean
          name: string
          sort: number
        }
        Insert: {
          code: string
          is_active?: boolean
          name: string
          sort: number
        }
        Update: {
          code?: string
          is_active?: boolean
          name?: string
          sort?: number
        }
        Relationships: []
      }
      debt_reminder_runs: {
        Row: {
          center_id: string
          sent_at: string
          week_start: string
        }
        Insert: {
          center_id: string
          sent_at?: string
          week_start: string
        }
        Update: {
          center_id?: string
          sent_at?: string
          week_start?: string
        }
        Relationships: [
          {
            foreignKeyName: "debt_reminder_runs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      diagnostic_clinical_forms: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          diagnostic_id: string
          form_code: string
          id: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          diagnostic_id: string
          form_code: string
          id?: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          diagnostic_id?: string
          form_code?: string
          id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "diagnostic_clinical_forms_diagnostic_fk"
            columns: ["diagnostic_id", "center_id"]
            isOneToOne: false
            referencedRelation: "diagnostics"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "diagnostic_clinical_forms_form_code_fkey"
            columns: ["form_code"]
            isOneToOne: false
            referencedRelation: "clinical_forms"
            referencedColumns: ["code"]
          },
        ]
      }
      diagnostic_referrals: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          diagnostic_id: string
          id: string
          note: string | null
          target_code: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          diagnostic_id: string
          id?: string
          note?: string | null
          target_code: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          diagnostic_id?: string
          id?: string
          note?: string | null
          target_code?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "diagnostic_referrals_diagnostic_fk"
            columns: ["diagnostic_id", "center_id"]
            isOneToOne: false
            referencedRelation: "diagnostics"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "diagnostic_referrals_target_code_fkey"
            columns: ["target_code"]
            isOneToOne: false
            referencedRelation: "referral_targets"
            referencedColumns: ["code"]
          },
        ]
      }
      diagnostics: {
        Row: {
          attachments: Json
          center_id: string
          conclusion: string | null
          conclusion_code: string | null
          created_at: string
          created_by: string | null
          custom_fields: Json
          date: string
          deleted_at: string | null
          id: string
          sounds: Json
          speech_areas: Json
          student_id: string
          teacher_id: string | null
          updated_at: string
        }
        Insert: {
          attachments?: Json
          center_id?: string
          conclusion?: string | null
          conclusion_code?: string | null
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          date?: string
          deleted_at?: string | null
          id?: string
          sounds?: Json
          speech_areas?: Json
          student_id: string
          teacher_id?: string | null
          updated_at?: string
        }
        Update: {
          attachments?: Json
          center_id?: string
          conclusion?: string | null
          conclusion_code?: string | null
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          date?: string
          deleted_at?: string | null
          id?: string
          sounds?: Json
          speech_areas?: Json
          student_id?: string
          teacher_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "diagnostics_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "diagnostics_conclusion_code_fkey"
            columns: ["conclusion_code"]
            isOneToOne: false
            referencedRelation: "speech_conclusions"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "diagnostics_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "diagnostics_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "diagnostics_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      discount_reasons: {
        Row: {
          center_id: string
          code: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          is_active: boolean
          name: string
          sort: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          code: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name: string
          sort?: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          code?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name?: string
          sort?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "discount_reasons_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      events: {
        Row: {
          attempts: number
          center_id: string
          claimed_at: string | null
          created_at: string
          id: number
          last_error: string | null
          payload: Json
          processed_at: string | null
          type: string
        }
        Insert: {
          attempts?: number
          center_id: string
          claimed_at?: string | null
          created_at?: string
          id?: number
          last_error?: string | null
          payload?: Json
          processed_at?: string | null
          type: string
        }
        Update: {
          attempts?: number
          center_id?: string
          claimed_at?: string | null
          created_at?: string
          id?: number
          last_error?: string | null
          payload?: Json
          processed_at?: string | null
          type?: string
        }
        Relationships: []
      }
      exercise_library: {
        Row: {
          age_from: number | null
          age_to: number | null
          area: string | null
          center_id: string | null
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          instructions: string | null
          is_active: boolean
          media_url: string | null
          sound: string | null
          stage_code: string | null
          tags: string[]
          title: string
          updated_at: string
        }
        Insert: {
          age_from?: number | null
          age_to?: number | null
          area?: string | null
          center_id?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          instructions?: string | null
          is_active?: boolean
          media_url?: string | null
          sound?: string | null
          stage_code?: string | null
          tags?: string[]
          title: string
          updated_at?: string
        }
        Update: {
          age_from?: number | null
          age_to?: number | null
          area?: string | null
          center_id?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          instructions?: string | null
          is_active?: boolean
          media_url?: string | null
          sound?: string | null
          stage_code?: string | null
          tags?: string[]
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_library_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      expense_categories: {
        Row: {
          center_id: string
          code: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          is_active: boolean
          name: string
          sort: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          code: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name: string
          sort?: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          code?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name?: string
          sort?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "expense_categories_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      expenses: {
        Row: {
          amount_tiyin: number
          category_id: string
          center_id: string
          comment: string | null
          created_at: string
          created_by: string | null
          id: string
          kind: string
          paid_at: string
          salary_month: string | null
          source_id: string | null
          teacher_id: string | null
          updated_at: string
          voids_expense_id: string | null
        }
        Insert: {
          amount_tiyin: number
          category_id: string
          center_id?: string
          comment?: string | null
          created_at?: string
          created_by?: string | null
          id?: string
          kind?: string
          paid_at?: string
          salary_month?: string | null
          source_id?: string | null
          teacher_id?: string | null
          updated_at?: string
          voids_expense_id?: string | null
        }
        Update: {
          amount_tiyin?: number
          category_id?: string
          center_id?: string
          comment?: string | null
          created_at?: string
          created_by?: string | null
          id?: string
          kind?: string
          paid_at?: string
          salary_month?: string | null
          source_id?: string | null
          teacher_id?: string | null
          updated_at?: string
          voids_expense_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "expenses_category_fk"
            columns: ["category_id", "center_id"]
            isOneToOne: false
            referencedRelation: "expense_categories"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "expenses_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "expenses_source_fk"
            columns: ["source_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payment_sources"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "expenses_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "expenses_void_fk"
            columns: ["voids_expense_id", "center_id"]
            isOneToOne: false
            referencedRelation: "expenses"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      financial_periods: {
        Row: {
          center_id: string
          closed_at: string | null
          closed_by: string | null
          created_at: string
          id: string
          month: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          closed_at?: string | null
          closed_by?: string | null
          created_at?: string
          id?: string
          month: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          closed_at?: string | null
          closed_by?: string | null
          created_at?: string
          id?: string
          month?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "financial_periods_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      funnel_events: {
        Row: {
          at: string
          by: string | null
          cause: string | null
          center_id: string
          from_stage: string | null
          id: number
          is_service: boolean
          student_id: string
          to_stage: string
        }
        Insert: {
          at?: string
          by?: string | null
          cause?: string | null
          center_id: string
          from_stage?: string | null
          id?: number
          is_service?: boolean
          student_id: string
          to_stage: string
        }
        Update: {
          at?: string
          by?: string | null
          cause?: string | null
          center_id?: string
          from_stage?: string | null
          id?: number
          is_service?: boolean
          student_id?: string
          to_stage?: string
        }
        Relationships: [
          {
            foreignKeyName: "funnel_events_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "funnel_events_from_stage_fkey"
            columns: ["from_stage"]
            isOneToOne: false
            referencedRelation: "funnel_stages"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "funnel_events_student_center_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "funnel_events_student_center_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "funnel_events_to_stage_fkey"
            columns: ["to_stage"]
            isOneToOne: false
            referencedRelation: "funnel_stages"
            referencedColumns: ["code"]
          },
        ]
      }
      funnel_stages: {
        Row: {
          code: string
          name: string
          sort: number
        }
        Insert: {
          code: string
          name: string
          sort: number
        }
        Update: {
          code?: string
          name?: string
          sort?: number
        }
        Relationships: []
      }
      goal_progress: {
        Row: {
          center_id: string
          conduct_key: string | null
          created_at: string
          created_by: string | null
          date: string
          deleted_at: string | null
          goal_id: string
          id: string
          lesson_id: string | null
          note: string | null
          score: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          conduct_key?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          goal_id: string
          id?: string
          lesson_id?: string | null
          note?: string | null
          score: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          conduct_key?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          goal_id?: string
          id?: string
          lesson_id?: string | null
          note?: string | null
          score?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "goal_progress_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "goal_progress_goal_fk"
            columns: ["goal_id", "center_id"]
            isOneToOne: false
            referencedRelation: "goals"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "goal_progress_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      goal_stages: {
        Row: {
          center_id: string
          code: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          is_active: boolean
          sort: number
          title: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          code: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          sort?: number
          title: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          code?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          sort?: number
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "goal_stages_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      goals: {
        Row: {
          achieved_at: string | null
          area: string | null
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          id: string
          sound: string | null
          stage_id: string
          status: string
          student_id: string
          target_date: string | null
          title: string
          updated_at: string
        }
        Insert: {
          achieved_at?: string | null
          area?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          sound?: string | null
          stage_id: string
          status?: string
          student_id: string
          target_date?: string | null
          title: string
          updated_at?: string
        }
        Update: {
          achieved_at?: string | null
          area?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          sound?: string | null
          stage_id?: string
          status?: string
          student_id?: string
          target_date?: string | null
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "goals_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "goals_stage_fk"
            columns: ["stage_id", "center_id"]
            isOneToOne: false
            referencedRelation: "goal_stages"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "goals_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "goals_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      group_students: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          group_id: string
          id: string
          joined_at: string
          left_at: string | null
          student_id: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          group_id: string
          id?: string
          joined_at?: string
          left_at?: string | null
          student_id: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          group_id?: string
          id?: string
          joined_at?: string
          left_at?: string | null
          student_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "group_students_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "group_students_group_fk"
            columns: ["group_id", "center_id"]
            isOneToOne: false
            referencedRelation: "groups"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "group_students_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "group_students_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      groups: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          id: string
          is_active: boolean
          max_students: number | null
          name: string
          room_id: string | null
          service_id: string | null
          teacher_id: string | null
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          max_students?: number | null
          name: string
          room_id?: string | null
          service_id?: string | null
          teacher_id?: string | null
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          max_students?: number | null
          name?: string
          room_id?: string | null
          service_id?: string | null
          teacher_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "groups_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "groups_room_fk"
            columns: ["room_id", "center_id"]
            isOneToOne: false
            referencedRelation: "rooms"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "groups_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "groups_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      homework: {
        Row: {
          assigned_at: string
          center_id: string
          conduct_key: string | null
          created_at: string
          created_by: string | null
          deleted_at: string | null
          due_on: string | null
          free_text: string | null
          id: string
          lesson_id: string | null
          parent_note: string | null
          status: string
          student_id: string
          teacher_feedback: string | null
          updated_at: string
        }
        Insert: {
          assigned_at?: string
          center_id?: string
          conduct_key?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          due_on?: string | null
          free_text?: string | null
          id?: string
          lesson_id?: string | null
          parent_note?: string | null
          status?: string
          student_id: string
          teacher_feedback?: string | null
          updated_at?: string
        }
        Update: {
          assigned_at?: string
          center_id?: string
          conduct_key?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          due_on?: string | null
          free_text?: string | null
          id?: string
          lesson_id?: string | null
          parent_note?: string | null
          status?: string
          student_id?: string
          teacher_feedback?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "homework_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "homework_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "homework_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "homework_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      homework_exercises: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          exercise_id: string
          homework_id: string
          id: string
          sort: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          exercise_id: string
          homework_id: string
          id?: string
          sort?: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          exercise_id?: string
          homework_id?: string
          id?: string
          sort?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "homework_exercises_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercise_library"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "homework_exercises_homework_fk"
            columns: ["homework_id", "center_id"]
            isOneToOne: false
            referencedRelation: "homework"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      installment_plans: {
        Row: {
          base_paid_tiyin: number
          cancelled_at: string | null
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          payer_id: string
          student_id: string
          subscription_id: string
          updated_at: string
        }
        Insert: {
          base_paid_tiyin: number
          cancelled_at?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          payer_id: string
          student_id: string
          subscription_id: string
          updated_at?: string
        }
        Update: {
          base_paid_tiyin?: number
          cancelled_at?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          payer_id?: string
          student_id?: string
          subscription_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "installment_plans_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "installment_plans_student_payer_fk"
            columns: ["student_id", "payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "student_payers"
            referencedColumns: ["student_id", "payer_id", "center_id"]
          },
          {
            foreignKeyName: "installment_plans_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
        ]
      }
      installments: {
        Row: {
          amount_tiyin: number
          center_id: string
          created_at: string
          created_by: string | null
          due_date: string
          due_notified_at: string | null
          id: string
          overdue_notified_at: string | null
          payer_id: string
          plan_id: string
          seq: number
          student_id: string
          subscription_id: string
          updated_at: string
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          due_date: string
          due_notified_at?: string | null
          id?: string
          overdue_notified_at?: string | null
          payer_id: string
          plan_id: string
          seq: number
          student_id: string
          subscription_id: string
          updated_at?: string
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          due_date?: string
          due_notified_at?: string | null
          id?: string
          overdue_notified_at?: string | null
          payer_id?: string
          plan_id?: string
          seq?: number
          student_id?: string
          subscription_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "installments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "installments_plan_fk"
            columns: [
              "plan_id",
              "subscription_id",
              "student_id",
              "payer_id",
              "center_id",
            ]
            isOneToOne: false
            referencedRelation: "installment_plans"
            referencedColumns: [
              "id",
              "subscription_id",
              "student_id",
              "payer_id",
              "center_id",
            ]
          },
          {
            foreignKeyName: "installments_student_payer_fk"
            columns: ["student_id", "payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "student_payers"
            referencedColumns: ["student_id", "payer_id", "center_id"]
          },
          {
            foreignKeyName: "installments_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
        ]
      }
      invitations: {
        Row: {
          accepted_at: string | null
          accepted_by: string | null
          center_id: string
          created_at: string
          created_by: string | null
          email: string | null
          expires_at: string
          full_name: string | null
          id: string
          payer_id: string | null
          phone: string | null
          role: string
          teacher_id: string | null
          token: string
        }
        Insert: {
          accepted_at?: string | null
          accepted_by?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          email?: string | null
          expires_at?: string
          full_name?: string | null
          id?: string
          payer_id?: string | null
          phone?: string | null
          role: string
          teacher_id?: string | null
          token?: string
        }
        Update: {
          accepted_at?: string | null
          accepted_by?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          email?: string | null
          expires_at?: string
          full_name?: string | null
          id?: string
          payer_id?: string | null
          phone?: string | null
          role?: string
          teacher_id?: string | null
          token?: string
        }
        Relationships: [
          {
            foreignKeyName: "invitations_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "invitations_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "invitations_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "invitations_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_confirmations: {
        Row: {
          center_id: string
          confirmed_at: string
          confirmed_by: string | null
          id: string
          lesson_id: string
          source: string
          student_id: string
        }
        Insert: {
          center_id: string
          confirmed_at?: string
          confirmed_by?: string | null
          id?: string
          lesson_id: string
          source?: string
          student_id: string
        }
        Update: {
          center_id?: string
          confirmed_at?: string
          confirmed_by?: string | null
          id?: string
          lesson_id?: string
          source?: string
          student_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_confirmations_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_confirmations_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_confirmations_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_confirmations_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_debt_covers: {
        Row: {
          attendance_id: string
          center_id: string
          closed_by: string | null
          closed_reason: string | null
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          price_tiyin: number
          student_id: string
          subscription_id: string
          updated_at: string
        }
        Insert: {
          attendance_id: string
          center_id?: string
          closed_by?: string | null
          closed_reason?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          price_tiyin: number
          student_id: string
          subscription_id: string
          updated_at?: string
        }
        Update: {
          attendance_id?: string
          center_id?: string
          closed_by?: string | null
          closed_reason?: string | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          price_tiyin?: number
          student_id?: string
          subscription_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_debt_covers_attendance_fk"
            columns: ["attendance_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "attendance"
            referencedColumns: ["id", "student_id", "center_id"]
          },
          {
            foreignKeyName: "lesson_debt_covers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_debt_covers_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
        ]
      }
      lesson_debt_writeoffs: {
        Row: {
          amount_tiyin: number
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          reason: string
          student_id: string
          updated_at: string
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          reason: string
          student_id: string
          updated_at?: string
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          reason?: string
          student_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_debt_writeoffs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_debt_writeoffs_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_debt_writeoffs_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_note_goal_scores: {
        Row: {
          center_id: string
          created_at: string
          goal_id: string
          id: string
          note: string | null
          note_id: string
          score: number
        }
        Insert: {
          center_id: string
          created_at?: string
          goal_id: string
          id?: string
          note?: string | null
          note_id: string
          score: number
        }
        Update: {
          center_id?: string
          created_at?: string
          goal_id?: string
          id?: string
          note?: string | null
          note_id?: string
          score?: number
        }
        Relationships: [
          {
            foreignKeyName: "lesson_note_goal_scores_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_note_goal_scores_goal_fk"
            columns: ["goal_id", "center_id"]
            isOneToOne: false
            referencedRelation: "goals"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_note_goal_scores_note_fk"
            columns: ["note_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lesson_notes"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_notes: {
        Row: {
          approved_at: string | null
          approved_by: string | null
          center_id: string
          conduct_key: string | null
          cost_tiyin: number | null
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          lesson_id: string
          model: string | null
          parent_summary: string | null
          raw_transcript: string | null
          soap: Json
          source: string
          status: string
          student_id: string
          teacher_id: string | null
          tokens_in: number | null
          tokens_out: number | null
          updated_at: string
        }
        Insert: {
          approved_at?: string | null
          approved_by?: string | null
          center_id?: string
          conduct_key?: string | null
          cost_tiyin?: number | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          lesson_id: string
          model?: string | null
          parent_summary?: string | null
          raw_transcript?: string | null
          soap?: Json
          source?: string
          status?: string
          student_id: string
          teacher_id?: string | null
          tokens_in?: number | null
          tokens_out?: number | null
          updated_at?: string
        }
        Update: {
          approved_at?: string | null
          approved_by?: string | null
          center_id?: string
          conduct_key?: string | null
          cost_tiyin?: number | null
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          lesson_id?: string
          model?: string | null
          parent_summary?: string | null
          raw_transcript?: string | null
          soap?: Json
          source?: string
          status?: string
          student_id?: string
          teacher_id?: string | null
          tokens_in?: number | null
          tokens_out?: number | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_notes_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_notes_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_notes_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_notes_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_participants: {
        Row: {
          center_id: string
          deleted_at: string | null
          ends_at: string
          lesson_id: string
          starts_at: string
          status: string
          student_id: string
          via_makeup: boolean
        }
        Insert: {
          center_id: string
          deleted_at?: string | null
          ends_at: string
          lesson_id: string
          starts_at: string
          status?: string
          student_id: string
          via_makeup?: boolean
        }
        Update: {
          center_id?: string
          deleted_at?: string | null
          ends_at?: string
          lesson_id?: string
          starts_at?: string
          status?: string
          student_id?: string
          via_makeup?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "lesson_participants_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_participants_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_participants_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_reminders_sent: {
        Row: {
          center_id: string
          lesson_id: string
          sent_at: string
          starts_at: string
        }
        Insert: {
          center_id: string
          lesson_id: string
          sent_at?: string
          starts_at: string
        }
        Update: {
          center_id?: string
          lesson_id?: string
          sent_at?: string
          starts_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_reminders_sent_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_reminders_sent_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lesson_voice_requests: {
        Row: {
          armed_at: string | null
          cancelled_at: string | null
          center_id: string
          chat_id: number | null
          consumed_at: string | null
          created_at: string
          expires_at: string
          id: string
          lesson_id: string
          requested_by: string
          student_id: string
          teacher_id: string | null
          token: string
        }
        Insert: {
          armed_at?: string | null
          cancelled_at?: string | null
          center_id: string
          chat_id?: number | null
          consumed_at?: string | null
          created_at?: string
          expires_at: string
          id?: string
          lesson_id: string
          requested_by: string
          student_id: string
          teacher_id?: string | null
          token: string
        }
        Update: {
          armed_at?: string | null
          cancelled_at?: string | null
          center_id?: string
          chat_id?: number | null
          consumed_at?: string | null
          created_at?: string
          expires_at?: string
          id?: string
          lesson_id?: string
          requested_by?: string
          student_id?: string
          teacher_id?: string | null
          token?: string
        }
        Relationships: [
          {
            foreignKeyName: "lesson_voice_requests_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lesson_voice_requests_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_voice_requests_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lesson_voice_requests_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      lessons: {
        Row: {
          cancel_reason: string | null
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          effective_teacher_id: string | null
          ends_at: string
          group_id: string | null
          id: string
          notes: string | null
          room_id: string | null
          series_id: string | null
          service_id: string | null
          starts_at: string
          status: string
          student_id: string | null
          substitute_teacher_id: string | null
          teacher_id: string
          updated_at: string
        }
        Insert: {
          cancel_reason?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          effective_teacher_id?: string | null
          ends_at: string
          group_id?: string | null
          id?: string
          notes?: string | null
          room_id?: string | null
          series_id?: string | null
          service_id?: string | null
          starts_at: string
          status?: string
          student_id?: string | null
          substitute_teacher_id?: string | null
          teacher_id: string
          updated_at?: string
        }
        Update: {
          cancel_reason?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          effective_teacher_id?: string | null
          ends_at?: string
          group_id?: string | null
          id?: string
          notes?: string | null
          room_id?: string | null
          series_id?: string | null
          service_id?: string | null
          starts_at?: string
          status?: string
          student_id?: string | null
          substitute_teacher_id?: string | null
          teacher_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "lessons_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "lessons_group_fk"
            columns: ["group_id", "center_id"]
            isOneToOne: false
            referencedRelation: "groups"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_room_fk"
            columns: ["room_id", "center_id"]
            isOneToOne: false
            referencedRelation: "rooms"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_substitute_teacher_fk"
            columns: ["substitute_teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "lessons_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      makeup_bookings: {
        Row: {
          center_id: string
          closed_at: string | null
          closed_reason: string | null
          created_at: string
          created_by: string | null
          credit_id: string
          id: string
          lesson_id: string
          student_id: string
          updated_at: string
        }
        Insert: {
          center_id: string
          closed_at?: string | null
          closed_reason?: string | null
          created_at?: string
          created_by?: string | null
          credit_id: string
          id?: string
          lesson_id: string
          student_id: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          closed_at?: string | null
          closed_reason?: string | null
          created_at?: string
          created_by?: string | null
          credit_id?: string
          id?: string
          lesson_id?: string
          student_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "makeup_bookings_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "makeup_bookings_credit_fk"
            columns: ["credit_id", "center_id"]
            isOneToOne: false
            referencedRelation: "makeup_credits"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_bookings_lesson_fk"
            columns: ["lesson_id", "center_id"]
            isOneToOne: false
            referencedRelation: "lessons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_bookings_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_bookings_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      makeup_credits: {
        Row: {
          cancel_reason: string | null
          cancelled_at: string | null
          center_id: string
          created_at: string
          expires_on: string
          id: string
          missed_on: string
          price_tiyin: number
          service_id: string | null
          source_attendance_id: string
          student_id: string
          subscription_id: string | null
          updated_at: string
          used_attendance_id: string | null
        }
        Insert: {
          cancel_reason?: string | null
          cancelled_at?: string | null
          center_id: string
          created_at?: string
          expires_on: string
          id?: string
          missed_on: string
          price_tiyin?: number
          service_id?: string | null
          source_attendance_id: string
          student_id: string
          subscription_id?: string | null
          updated_at?: string
          used_attendance_id?: string | null
        }
        Update: {
          cancel_reason?: string | null
          cancelled_at?: string | null
          center_id?: string
          created_at?: string
          expires_on?: string
          id?: string
          missed_on?: string
          price_tiyin?: number
          service_id?: string | null
          source_attendance_id?: string
          student_id?: string
          subscription_id?: string | null
          updated_at?: string
          used_attendance_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "makeup_credits_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "makeup_credits_source_fk"
            columns: ["source_attendance_id", "center_id"]
            isOneToOne: false
            referencedRelation: "attendance"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_credits_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_credits_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "makeup_credits_used_fk"
            columns: ["used_attendance_id", "center_id"]
            isOneToOne: false
            referencedRelation: "attendance"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      makeup_policies: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          disabled_at: string | null
          id: string
          per_subscription_limit: number | null
          updated_at: string
          valid_days: number
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          disabled_at?: string | null
          id?: string
          per_subscription_limit?: number | null
          updated_at?: string
          valid_days: number
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          disabled_at?: string | null
          id?: string
          per_subscription_limit?: number | null
          updated_at?: string
          valid_days?: number
        }
        Relationships: [
          {
            foreignKeyName: "makeup_policies_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      memberships: {
        Row: {
          center_id: string
          created_at: string
          payer_id: string | null
          role: string
          teacher_id: string | null
          user_id: string
        }
        Insert: {
          center_id: string
          created_at?: string
          payer_id?: string | null
          role: string
          teacher_id?: string | null
          user_id: string
        }
        Update: {
          center_id?: string
          created_at?: string
          payer_id?: string | null
          role?: string
          teacher_id?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "memberships_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "memberships_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "memberships_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "memberships_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      message_templates: {
        Row: {
          center_id: string | null
          channel: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          event_type: string
          id: string
          is_active: boolean
          text: string
          updated_at: string
        }
        Insert: {
          center_id?: string | null
          channel: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          event_type: string
          id?: string
          is_active?: boolean
          text: string
          updated_at?: string
        }
        Update: {
          center_id?: string | null
          channel?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          event_type?: string
          id?: string
          is_active?: boolean
          text?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "message_templates_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "message_templates_event_type_fk"
            columns: ["event_type"]
            isOneToOne: false
            referencedRelation: "notification_event_types"
            referencedColumns: ["event_type"]
          },
        ]
      }
      monthly_reports: {
        Row: {
          center_id: string
          first_sent_at: string | null
          generated_at: string
          generated_by: string | null
          id: string
          last_event_id: number | null
          last_sent_at: string | null
          period_month: string
          queued_at: string | null
          sent_count: number
          stats: Json
          student_id: string
          summary_text: string | null
          teacher_comment: string | null
        }
        Insert: {
          center_id: string
          first_sent_at?: string | null
          generated_at?: string
          generated_by?: string | null
          id?: string
          last_event_id?: number | null
          last_sent_at?: string | null
          period_month: string
          queued_at?: string | null
          sent_count?: number
          stats?: Json
          student_id: string
          summary_text?: string | null
          teacher_comment?: string | null
        }
        Update: {
          center_id?: string
          first_sent_at?: string | null
          generated_at?: string
          generated_by?: string | null
          id?: string
          last_event_id?: number | null
          last_sent_at?: string | null
          period_month?: string
          queued_at?: string | null
          sent_count?: number
          stats?: Json
          student_id?: string
          summary_text?: string | null
          teacher_comment?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "monthly_reports_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "monthly_reports_last_event_id_fkey"
            columns: ["last_event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "monthly_reports_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "monthly_reports_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      notification_event_types: {
        Row: {
          audience: string
          channels: string[]
          description: string
          event_type: string
          mandatory: boolean
          subject_required: boolean
        }
        Insert: {
          audience?: string
          channels?: string[]
          description: string
          event_type: string
          mandatory?: boolean
          subject_required?: boolean
        }
        Update: {
          audience?: string
          channels?: string[]
          description?: string
          event_type?: string
          mandatory?: boolean
          subject_required?: boolean
        }
        Relationships: []
      }
      notification_log: {
        Row: {
          attempts: number
          center_id: string
          channel: string
          created_at: string
          error: string | null
          event_id: number
          id: string
          recipient_user_id: string | null
          sent_at: string | null
          status: string
          subject_id: string | null
          text: string | null
          updated_at: string
        }
        Insert: {
          attempts?: number
          center_id: string
          channel: string
          created_at?: string
          error?: string | null
          event_id: number
          id?: string
          recipient_user_id?: string | null
          sent_at?: string | null
          status?: string
          subject_id?: string | null
          text?: string | null
          updated_at?: string
        }
        Update: {
          attempts?: number
          center_id?: string
          channel?: string
          created_at?: string
          error?: string | null
          event_id?: number
          id?: string
          recipient_user_id?: string | null
          sent_at?: string | null
          status?: string
          subject_id?: string | null
          text?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "notification_log_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "notification_log_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "notification_log_subject_fk"
            columns: ["subject_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "notification_log_subject_fk"
            columns: ["subject_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      payer_telegram_invites: {
        Row: {
          center_id: string
          code_hash: string
          created_at: string
          created_by: string | null
          expires_at: string
          id: string
          payer_id: string
          revoked_at: string | null
          used_at: string | null
          used_by: string | null
          used_chat_id: number | null
          used_tg_name: string | null
        }
        Insert: {
          center_id: string
          code_hash: string
          created_at?: string
          created_by?: string | null
          expires_at: string
          id?: string
          payer_id: string
          revoked_at?: string | null
          used_at?: string | null
          used_by?: string | null
          used_chat_id?: number | null
          used_tg_name?: string | null
        }
        Update: {
          center_id?: string
          code_hash?: string
          created_at?: string
          created_by?: string | null
          expires_at?: string
          id?: string
          payer_id?: string
          revoked_at?: string | null
          used_at?: string | null
          used_by?: string | null
          used_chat_id?: number | null
          used_tg_name?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "payer_telegram_invites_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "payer_telegram_invites_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "payer_telegram_invites_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      payers: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          email: string | null
          full_name: string
          id: string
          notes: string | null
          phone: string
          phone_alt: string | null
          relation: string | null
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          email?: string | null
          full_name: string
          id?: string
          notes?: string | null
          phone: string
          phone_alt?: string | null
          relation?: string | null
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          email?: string | null
          full_name?: string
          id?: string
          notes?: string | null
          phone?: string
          phone_alt?: string | null
          relation?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "payers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      payment_sources: {
        Row: {
          center_id: string
          code: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          is_active: boolean
          name: string
          sort: number
          updated_at: string
        }
        Insert: {
          center_id?: string
          code: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name: string
          sort?: number
          updated_at?: string
        }
        Update: {
          center_id?: string
          code?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name?: string
          sort?: number
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "payment_sources_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      payment_voids: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          payment_id: string
          reason: string
          updated_at: string
          voided_payment_id: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          payment_id: string
          reason: string
          updated_at?: string
          voided_payment_id: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          payment_id?: string
          reason?: string
          updated_at?: string
          voided_payment_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "payment_voids_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "payment_voids_payment_fk"
            columns: ["payment_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payments"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "payment_voids_voided_fk"
            columns: ["voided_payment_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payments"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      payments: {
        Row: {
          amount_tiyin: number
          center_id: string
          comment: string | null
          covers_lesson_debt: boolean
          created_at: string
          created_by: string | null
          id: string
          kind: string
          paid_at: string
          payer_id: string
          source_id: string | null
          student_id: string | null
          subscription_id: string | null
          updated_at: string
          voids_payment_id: string | null
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          comment?: string | null
          covers_lesson_debt?: boolean
          created_at?: string
          created_by?: string | null
          id?: string
          kind?: string
          paid_at?: string
          payer_id: string
          source_id?: string | null
          student_id?: string | null
          subscription_id?: string | null
          updated_at?: string
          voids_payment_id?: string | null
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          comment?: string | null
          covers_lesson_debt?: boolean
          created_at?: string
          created_by?: string | null
          id?: string
          kind?: string
          paid_at?: string
          payer_id?: string
          source_id?: string | null
          student_id?: string | null
          subscription_id?: string | null
          updated_at?: string
          voids_payment_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "payments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "payments_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "payments_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "payments_source_fk"
            columns: ["source_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payment_sources"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "payments_student_payer_fk"
            columns: ["student_id", "payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "student_payers"
            referencedColumns: ["student_id", "payer_id", "center_id"]
          },
          {
            foreignKeyName: "payments_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
          {
            foreignKeyName: "payments_void_fk"
            columns: ["voids_payment_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payments"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      plan_modules: {
        Row: {
          module_code: string
          plan_code: string
        }
        Insert: {
          module_code: string
          plan_code: string
        }
        Update: {
          module_code?: string
          plan_code?: string
        }
        Relationships: [
          {
            foreignKeyName: "plan_modules_module_code_fkey"
            columns: ["module_code"]
            isOneToOne: false
            referencedRelation: "app_modules"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "plan_modules_plan_code_fkey"
            columns: ["plan_code"]
            isOneToOne: false
            referencedRelation: "plans"
            referencedColumns: ["code"]
          },
        ]
      }
      plans: {
        Row: {
          code: string
          created_at: string
          is_public: boolean
          limits: Json
          name: string
          price_tiyin: number
          sort: number
          updated_at: string
        }
        Insert: {
          code: string
          created_at?: string
          is_public?: boolean
          limits: Json
          name: string
          price_tiyin: number
          sort?: number
          updated_at?: string
        }
        Update: {
          code?: string
          created_at?: string
          is_public?: boolean
          limits?: Json
          name?: string
          price_tiyin?: number
          sort?: number
          updated_at?: string
        }
        Relationships: []
      }
      platform_admins: {
        Row: {
          created_at: string
          email: string
          note: string | null
        }
        Insert: {
          created_at?: string
          email: string
          note?: string | null
        }
        Update: {
          created_at?: string
          email?: string
          note?: string | null
        }
        Relationships: []
      }
      platform_center_actions: {
        Row: {
          action: string
          center_id: string
          created_at: string
          created_by: string | null
          details: Json
          id: string
          reason: string
        }
        Insert: {
          action: string
          center_id: string
          created_at?: string
          created_by?: string | null
          details?: Json
          id?: string
          reason: string
        }
        Update: {
          action?: string
          center_id?: string
          created_at?: string
          created_by?: string | null
          details?: Json
          id?: string
          reason?: string
        }
        Relationships: [
          {
            foreignKeyName: "platform_center_actions_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      platform_payments: {
        Row: {
          amount_tiyin: number | null
          center_id: string
          claimed_amount_tiyin: number
          claimed_months: number
          claimed_plan: string
          confirmed_at: string | null
          confirmed_by: string | null
          created_at: string
          id: string
          months: number | null
          note: string | null
          plan: string | null
          receipt_received: boolean
          reject_reason: string | null
          rejected_at: string | null
          rejected_by: string | null
          source: string
          submitted_by: string | null
          updated_at: string
          withdrawn_at: string | null
        }
        Insert: {
          amount_tiyin?: number | null
          center_id: string
          claimed_amount_tiyin: number
          claimed_months: number
          claimed_plan: string
          confirmed_at?: string | null
          confirmed_by?: string | null
          created_at?: string
          id?: string
          months?: number | null
          note?: string | null
          plan?: string | null
          receipt_received?: boolean
          reject_reason?: string | null
          rejected_at?: string | null
          rejected_by?: string | null
          source: string
          submitted_by?: string | null
          updated_at?: string
          withdrawn_at?: string | null
        }
        Update: {
          amount_tiyin?: number | null
          center_id?: string
          claimed_amount_tiyin?: number
          claimed_months?: number
          claimed_plan?: string
          confirmed_at?: string | null
          confirmed_by?: string | null
          created_at?: string
          id?: string
          months?: number | null
          note?: string | null
          plan?: string | null
          receipt_received?: boolean
          reject_reason?: string | null
          rejected_at?: string | null
          rejected_by?: string | null
          source?: string
          submitted_by?: string | null
          updated_at?: string
          withdrawn_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "platform_payments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "platform_payments_claimed_plan_fkey"
            columns: ["claimed_plan"]
            isOneToOne: false
            referencedRelation: "plans"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "platform_payments_plan_fkey"
            columns: ["plan"]
            isOneToOne: false
            referencedRelation: "plans"
            referencedColumns: ["code"]
          },
        ]
      }
      prosody_assessments: {
        Row: {
          breathing: string | null
          center_id: string
          conclusion: string | null
          created_at: string
          created_by: string | null
          date: string
          deleted_at: string | null
          id: string
          intonation: string | null
          logical_stress: string | null
          rhythm: string | null
          student_id: string
          teacher_id: string | null
          tempo: string | null
          updated_at: string
          voice: string | null
        }
        Insert: {
          breathing?: string | null
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          id?: string
          intonation?: string | null
          logical_stress?: string | null
          rhythm?: string | null
          student_id: string
          teacher_id?: string | null
          tempo?: string | null
          updated_at?: string
          voice?: string | null
        }
        Update: {
          breathing?: string | null
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          id?: string
          intonation?: string | null
          logical_stress?: string | null
          rhythm?: string | null
          student_id?: string
          teacher_id?: string | null
          tempo?: string | null
          updated_at?: string
          voice?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "prosody_assessments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "prosody_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "prosody_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "prosody_assessments_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      reading_writing_assessments: {
        Row: {
          center_id: string
          conclusion: string | null
          created_at: string
          created_by: string | null
          date: string
          deleted_at: string | null
          id: string
          reading_comprehension: string | null
          reading_errors: string[]
          reading_method: string | null
          reading_pace: string | null
          student_id: string
          teacher_id: string | null
          updated_at: string
          writing_errors: string[]
          writing_quality: string | null
        }
        Insert: {
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          id?: string
          reading_comprehension?: string | null
          reading_errors?: string[]
          reading_method?: string | null
          reading_pace?: string | null
          student_id: string
          teacher_id?: string | null
          updated_at?: string
          writing_errors?: string[]
          writing_quality?: string | null
        }
        Update: {
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          id?: string
          reading_comprehension?: string | null
          reading_errors?: string[]
          reading_method?: string | null
          reading_pace?: string | null
          student_id?: string
          teacher_id?: string | null
          updated_at?: string
          writing_errors?: string[]
          writing_quality?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "reading_writing_assessments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "reading_writing_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "reading_writing_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "reading_writing_assessments_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      receptionist_chat_links: {
        Row: {
          center_id: string
          closed_at: string | null
          created_at: string
          receptionist_chat_id: string
          telegram_chat_id: number
        }
        Insert: {
          center_id: string
          closed_at?: string | null
          created_at?: string
          receptionist_chat_id: string
          telegram_chat_id: number
        }
        Update: {
          center_id?: string
          closed_at?: string | null
          created_at?: string
          receptionist_chat_id?: string
          telegram_chat_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "receptionist_chat_links_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "receptionist_chat_links_chat_fk"
            columns: ["receptionist_chat_id", "center_id"]
            isOneToOne: false
            referencedRelation: "receptionist_chats"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      receptionist_chat_states: {
        Row: {
          code: string
          sort: number
          title: string
        }
        Insert: {
          code: string
          sort: number
          title: string
        }
        Update: {
          code?: string
          sort?: number
          title?: string
        }
        Relationships: []
      }
      receptionist_chats: {
        Row: {
          booking_request_id: string | null
          center_id: string
          closed_at: string | null
          consent_at: string
          created_at: string
          deleted_at: string | null
          handed_off_at: string | null
          handoff_reason: string | null
          id: string
          last_message_at: string
          state: string
          updated_at: string
        }
        Insert: {
          booking_request_id?: string | null
          center_id: string
          closed_at?: string | null
          consent_at?: string
          created_at?: string
          deleted_at?: string | null
          handed_off_at?: string | null
          handoff_reason?: string | null
          id?: string
          last_message_at?: string
          state?: string
          updated_at?: string
        }
        Update: {
          booking_request_id?: string | null
          center_id?: string
          closed_at?: string | null
          consent_at?: string
          created_at?: string
          deleted_at?: string | null
          handed_off_at?: string | null
          handoff_reason?: string | null
          id?: string
          last_message_at?: string
          state?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "receptionist_chats_booking_request_id_fkey"
            columns: ["booking_request_id"]
            isOneToOne: false
            referencedRelation: "booking_requests"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "receptionist_chats_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "receptionist_chats_handoff_reason_fkey"
            columns: ["handoff_reason"]
            isOneToOne: false
            referencedRelation: "receptionist_handoff_reasons"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "receptionist_chats_state_fkey"
            columns: ["state"]
            isOneToOne: false
            referencedRelation: "receptionist_chat_states"
            referencedColumns: ["code"]
          },
        ]
      }
      receptionist_handoff_reasons: {
        Row: {
          code: string
          sort: number
          title: string
          why_text: string
        }
        Insert: {
          code: string
          sort: number
          title: string
          why_text: string
        }
        Update: {
          code?: string
          sort?: number
          title?: string
          why_text?: string
        }
        Relationships: []
      }
      receptionist_messages: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          delivered_at: string | null
          delivery_attempts: number
          delivery_claimed_at: string | null
          delivery_failed_at: string | null
          id: string
          intent: string | null
          receptionist_chat_id: string
          redacted_at: string | null
          role: string
          text: string | null
          tg_message_id: number | null
        }
        Insert: {
          center_id: string
          created_at?: string
          created_by?: string | null
          delivered_at?: string | null
          delivery_attempts?: number
          delivery_claimed_at?: string | null
          delivery_failed_at?: string | null
          id?: string
          intent?: string | null
          receptionist_chat_id: string
          redacted_at?: string | null
          role: string
          text?: string | null
          tg_message_id?: number | null
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          delivered_at?: string | null
          delivery_attempts?: number
          delivery_claimed_at?: string | null
          delivery_failed_at?: string | null
          id?: string
          intent?: string | null
          receptionist_chat_id?: string
          redacted_at?: string | null
          role?: string
          text?: string | null
          tg_message_id?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "receptionist_messages_chat_fk"
            columns: ["receptionist_chat_id", "center_id"]
            isOneToOne: false
            referencedRelation: "receptionist_chats"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      receptionist_turns: {
        Row: {
          center_id: string
          cost_tiyin: number
          created_at: string
          finished_at: string | null
          id: string
          model: string | null
          receptionist_chat_id: string
          status: string
          tokens_in: number
          tokens_out: number
        }
        Insert: {
          center_id: string
          cost_tiyin?: number
          created_at?: string
          finished_at?: string | null
          id?: string
          model?: string | null
          receptionist_chat_id: string
          status?: string
          tokens_in?: number
          tokens_out?: number
        }
        Update: {
          center_id?: string
          cost_tiyin?: number
          created_at?: string
          finished_at?: string | null
          id?: string
          model?: string | null
          receptionist_chat_id?: string
          status?: string
          tokens_in?: number
          tokens_out?: number
        }
        Relationships: [
          {
            foreignKeyName: "receptionist_turns_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "receptionist_turns_chat_fk"
            columns: ["receptionist_chat_id", "center_id"]
            isOneToOne: false
            referencedRelation: "receptionist_chats"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      receptionist_unanswered_sent: {
        Row: {
          center_id: string
          message_id: string
          receptionist_chat_id: string
          sent_at: string
        }
        Insert: {
          center_id: string
          message_id: string
          receptionist_chat_id: string
          sent_at?: string
        }
        Update: {
          center_id?: string
          message_id?: string
          receptionist_chat_id?: string
          sent_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "receptionist_unanswered_sent_chat_fk"
            columns: ["receptionist_chat_id", "center_id"]
            isOneToOne: false
            referencedRelation: "receptionist_chats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "receptionist_unanswered_sent_message_fk"
            columns: ["message_id", "receptionist_chat_id", "center_id"]
            isOneToOne: false
            referencedRelation: "receptionist_messages"
            referencedColumns: ["id", "receptionist_chat_id", "center_id"]
          },
        ]
      }
      referral_targets: {
        Row: {
          code: string
          is_active: boolean
          name: string
          sort: number
        }
        Insert: {
          code: string
          is_active?: boolean
          name: string
          sort: number
        }
        Update: {
          code?: string
          is_active?: boolean
          name?: string
          sort?: number
        }
        Relationships: []
      }
      rooms: {
        Row: {
          capacity: number
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          id: string
          is_active: boolean
          name: string
          updated_at: string
        }
        Insert: {
          capacity?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name: string
          updated_at?: string
        }
        Update: {
          capacity?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          name?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "rooms_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      salary_adjustments: {
        Row: {
          amount_tiyin: number
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          month: string
          reason: string
          teacher_id: string
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          month: string
          reason: string
          teacher_id: string
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          month?: string
          reason?: string
          teacher_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "salary_adjustments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "salary_adjustments_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      salary_runs: {
        Row: {
          approved_at: string
          approved_by: string | null
          cancelled_at: string | null
          cancelled_by: string | null
          center_id: string
          id: string
          lines: Json
          month: string
          teacher_id: string
          total_tiyin: number
        }
        Insert: {
          approved_at?: string
          approved_by?: string | null
          cancelled_at?: string | null
          cancelled_by?: string | null
          center_id?: string
          id?: string
          lines: Json
          month: string
          teacher_id: string
          total_tiyin: number
        }
        Update: {
          approved_at?: string
          approved_by?: string | null
          cancelled_at?: string | null
          cancelled_by?: string | null
          center_id?: string
          id?: string
          lines?: Json
          month?: string
          teacher_id?: string
          total_tiyin?: number
        }
        Relationships: [
          {
            foreignKeyName: "salary_runs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "salary_runs_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      saved_filters: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          name: string
          page: string
          params: Json
          updated_at: string
          user_id: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          name: string
          page: string
          params?: Json
          updated_at?: string
          user_id?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          name?: string
          page?: string
          params?: Json
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "saved_filters_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      services: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          default_price_tiyin: number | null
          deleted_at: string | null
          duration_min: number
          id: string
          is_active: boolean
          kind: string
          name: string
          show_price_to_clients: boolean
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          default_price_tiyin?: number | null
          deleted_at?: string | null
          duration_min?: number
          id?: string
          is_active?: boolean
          kind?: string
          name: string
          show_price_to_clients?: boolean
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          default_price_tiyin?: number | null
          deleted_at?: string | null
          duration_min?: number
          id?: string
          is_active?: boolean
          kind?: string
          name?: string
          show_price_to_clients?: boolean
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "services_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      speech_conclusions: {
        Row: {
          code: string
          is_active: boolean
          name: string
          sort: number
        }
        Insert: {
          code: string
          is_active?: boolean
          name: string
          sort: number
        }
        Update: {
          code?: string
          is_active?: boolean
          name?: string
          sort?: number
        }
        Relationships: []
      }
      student_anamnesis: {
        Row: {
          apgar_note: string | null
          babbling_age: string | null
          birth_course: string | null
          birth_number: number | null
          center_id: string
          collected_at: string | null
          cooing_age: string | null
          created_at: string
          created_by: string | null
          early_development: string | null
          first_words_age: string | null
          hearing_note: string | null
          heredity: string | null
          id: string
          illnesses_injuries: string | null
          notes: string | null
          phrase_speech_age: string | null
          pregnancy_course: string | null
          pregnancy_number: number | null
          student_id: string
          upbringing_conditions: string | null
          updated_at: string
          updated_by: string | null
          vision_note: string | null
        }
        Insert: {
          apgar_note?: string | null
          babbling_age?: string | null
          birth_course?: string | null
          birth_number?: number | null
          center_id?: string
          collected_at?: string | null
          cooing_age?: string | null
          created_at?: string
          created_by?: string | null
          early_development?: string | null
          first_words_age?: string | null
          hearing_note?: string | null
          heredity?: string | null
          id?: string
          illnesses_injuries?: string | null
          notes?: string | null
          phrase_speech_age?: string | null
          pregnancy_course?: string | null
          pregnancy_number?: number | null
          student_id: string
          upbringing_conditions?: string | null
          updated_at?: string
          updated_by?: string | null
          vision_note?: string | null
        }
        Update: {
          apgar_note?: string | null
          babbling_age?: string | null
          birth_course?: string | null
          birth_number?: number | null
          center_id?: string
          collected_at?: string | null
          cooing_age?: string | null
          created_at?: string
          created_by?: string | null
          early_development?: string | null
          first_words_age?: string | null
          hearing_note?: string | null
          heredity?: string | null
          id?: string
          illnesses_injuries?: string | null
          notes?: string | null
          phrase_speech_age?: string | null
          pregnancy_course?: string | null
          pregnancy_number?: number | null
          student_id?: string
          upbringing_conditions?: string | null
          updated_at?: string
          updated_by?: string | null
          vision_note?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "student_anamnesis_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "student_anamnesis_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "student_anamnesis_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      student_articulation: {
        Row: {
          bite: string | null
          center_id: string
          collected_at: string | null
          created_at: string
          created_by: string | null
          frenulum: string | null
          hard_palate: string | null
          id: string
          lips_mobility: string | null
          lips_structure: string[] | null
          notes: string | null
          soft_palate: string[] | null
          student_id: string
          teeth: string[] | null
          tongue_mobility: string | null
          tongue_structure: string[] | null
          updated_at: string
          updated_by: string | null
        }
        Insert: {
          bite?: string | null
          center_id?: string
          collected_at?: string | null
          created_at?: string
          created_by?: string | null
          frenulum?: string | null
          hard_palate?: string | null
          id?: string
          lips_mobility?: string | null
          lips_structure?: string[] | null
          notes?: string | null
          soft_palate?: string[] | null
          student_id: string
          teeth?: string[] | null
          tongue_mobility?: string | null
          tongue_structure?: string[] | null
          updated_at?: string
          updated_by?: string | null
        }
        Update: {
          bite?: string | null
          center_id?: string
          collected_at?: string | null
          created_at?: string
          created_by?: string | null
          frenulum?: string | null
          hard_palate?: string | null
          id?: string
          lips_mobility?: string | null
          lips_structure?: string[] | null
          notes?: string | null
          soft_palate?: string[] | null
          student_id?: string
          teeth?: string[] | null
          tongue_mobility?: string | null
          tongue_structure?: string[] | null
          updated_at?: string
          updated_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "student_articulation_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "student_articulation_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "student_articulation_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      student_payers: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          payer_id: string
          student_id: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          payer_id: string
          student_id: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          payer_id?: string
          student_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "student_payers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "student_payers_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "student_payers_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "student_payers_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "student_payers_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      students: {
        Row: {
          birth_date: string | null
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          full_name: string
          funnel_stage: string
          gender: string | null
          id: string
          notes: string | null
          payer_id: string
          primary_teacher_id: string | null
          source: string | null
          started_at: string | null
          status: string
          updated_at: string
        }
        Insert: {
          birth_date?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          full_name: string
          funnel_stage?: string
          gender?: string | null
          id?: string
          notes?: string | null
          payer_id: string
          primary_teacher_id?: string | null
          source?: string | null
          started_at?: string | null
          status?: string
          updated_at?: string
        }
        Update: {
          birth_date?: string | null
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          full_name?: string
          funnel_stage?: string
          gender?: string | null
          id?: string
          notes?: string | null
          payer_id?: string
          primary_teacher_id?: string | null
          source?: string | null
          started_at?: string | null
          status?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "students_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "students_funnel_stage_fkey"
            columns: ["funnel_stage"]
            isOneToOne: false
            referencedRelation: "funnel_stages"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "students_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "students_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "students_primary_teacher_fk"
            columns: ["primary_teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      subscription_freezes: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          period: unknown
          reason: string | null
          subscription_id: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          period: unknown
          reason?: string | null
          subscription_id: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          period?: unknown
          reason?: string | null
          subscription_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_freezes_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_freezes_sub_fk"
            columns: ["subscription_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      subscription_period_reminders_sent: {
        Row: {
          center_id: string
          ends_at: string
          sent_at: string
          subscription_id: string
        }
        Insert: {
          center_id: string
          ends_at: string
          sent_at?: string
          subscription_id: string
        }
        Update: {
          center_id?: string
          ends_at?: string
          sent_at?: string
          subscription_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_period_reminders_sent_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_period_reminders_sent_sub_fk"
            columns: ["subscription_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      subscription_reminders_sent: {
        Row: {
          center_id: string
          kind: string
          sent_at: string
          until: string
        }
        Insert: {
          center_id: string
          kind: string
          sent_at?: string
          until: string
        }
        Update: {
          center_id?: string
          kind?: string
          sent_at?: string
          until?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_reminders_sent_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      subscription_shortfall_writeoffs: {
        Row: {
          amount_tiyin: number
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          reason: string
          student_id: string
          subscription_id: string
          updated_at: string
        }
        Insert: {
          amount_tiyin: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          reason: string
          student_id: string
          subscription_id: string
          updated_at?: string
        }
        Update: {
          amount_tiyin?: number
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          reason?: string
          student_id?: string
          subscription_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_shortfall_writeoffs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_shortfall_writeoffs_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
        ]
      }
      subscription_type_extra_services: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          service_id: string
          type_id: string
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          service_id: string
          type_id: string
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          service_id?: string
          type_id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_type_extra_services_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_type_extra_services_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscription_type_extra_services_type_fk"
            columns: ["type_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscription_types"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      subscription_types: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          id: string
          is_active: boolean
          kind: string
          lessons_count: number | null
          name: string
          period_days: number | null
          price_tiyin: number
          service_id: string | null
          updated_at: string
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          kind?: string
          lessons_count?: number | null
          name: string
          period_days?: number | null
          price_tiyin: number
          service_id?: string | null
          updated_at?: string
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          id?: string
          is_active?: boolean
          kind?: string
          lessons_count?: number | null
          name?: string
          period_days?: number | null
          price_tiyin?: number
          service_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscription_types_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscription_types_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      subscriptions: {
        Row: {
          allow_negative: boolean
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          discount_reason_id: string | null
          ends_at: string | null
          id: string
          lesson_price_tiyin: number | null
          lessons_total: number | null
          lessons_used: number
          lessons_written_off: number
          list_price_tiyin: number | null
          notes: string | null
          paid_tiyin: number
          payer_id: string
          price_tiyin: number
          sale_key: string | null
          settled_worked_tiyin: number | null
          shortfall_written_off_tiyin: number
          starts_at: string
          status: string
          student_id: string
          type_id: string | null
          updated_at: string
        }
        Insert: {
          allow_negative?: boolean
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          discount_reason_id?: string | null
          ends_at?: string | null
          id?: string
          lesson_price_tiyin?: number | null
          lessons_total?: number | null
          lessons_used?: number
          lessons_written_off?: number
          list_price_tiyin?: number | null
          notes?: string | null
          paid_tiyin?: number
          payer_id: string
          price_tiyin: number
          sale_key?: string | null
          settled_worked_tiyin?: number | null
          shortfall_written_off_tiyin?: number
          starts_at: string
          status?: string
          student_id: string
          type_id?: string | null
          updated_at?: string
        }
        Update: {
          allow_negative?: boolean
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          discount_reason_id?: string | null
          ends_at?: string | null
          id?: string
          lesson_price_tiyin?: number | null
          lessons_total?: number | null
          lessons_used?: number
          lessons_written_off?: number
          list_price_tiyin?: number | null
          notes?: string | null
          paid_tiyin?: number
          payer_id?: string
          price_tiyin?: number
          sale_key?: string | null
          settled_worked_tiyin?: number | null
          shortfall_written_off_tiyin?: number
          starts_at?: string
          status?: string
          student_id?: string
          type_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "subscriptions_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "subscriptions_discount_reason_fk"
            columns: ["discount_reason_id", "center_id"]
            isOneToOne: false
            referencedRelation: "discount_reasons"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscriptions_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscriptions_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscriptions_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscriptions_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "subscriptions_type_fk"
            columns: ["type_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscription_types"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      syllable_assessments: {
        Row: {
          affected_classes: string[]
          center_id: string
          conclusion: string | null
          created_at: string
          created_by: string | null
          date: string
          deleted_at: string | null
          error_types: string[]
          id: string
          student_id: string
          teacher_id: string | null
          updated_at: string
        }
        Insert: {
          affected_classes?: string[]
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          error_types?: string[]
          id?: string
          student_id: string
          teacher_id?: string | null
          updated_at?: string
        }
        Update: {
          affected_classes?: string[]
          center_id?: string
          conclusion?: string | null
          created_at?: string
          created_by?: string | null
          date?: string
          deleted_at?: string | null
          error_types?: string[]
          id?: string
          student_id?: string
          teacher_id?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "syllable_assessments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "syllable_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "syllable_assessments_student_fk"
            columns: ["student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "syllable_assessments_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      teacher_rates: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          id: string
          model: string
          service_id: string | null
          teacher_id: string
          valid_from: string
          value: number
        }
        Insert: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          model: string
          service_id?: string | null
          teacher_id: string
          valid_from?: string
          value: number
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          id?: string
          model?: string
          service_id?: string | null
          teacher_id?: string
          valid_from?: string
          value?: number
        }
        Relationships: [
          {
            foreignKeyName: "teacher_rates_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "teacher_rates_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "teacher_rates_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      teacher_schedule_sent: {
        Row: {
          center_id: string
          day: string
          sent_at: string
          teacher_id: string
        }
        Insert: {
          center_id: string
          day: string
          sent_at?: string
          teacher_id: string
        }
        Update: {
          center_id?: string
          day?: string
          sent_at?: string
          teacher_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "teacher_schedule_sent_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "teacher_schedule_sent_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      teacher_work_hours: {
        Row: {
          center_id: string
          created_at: string
          created_by: string | null
          deleted_at: string | null
          ends_at: string
          id: string
          starts_at: string
          teacher_id: string
          updated_at: string
          weekday: number
        }
        Insert: {
          center_id: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          ends_at: string
          id?: string
          starts_at: string
          teacher_id: string
          updated_at?: string
          weekday: number
        }
        Update: {
          center_id?: string
          created_at?: string
          created_by?: string | null
          deleted_at?: string | null
          ends_at?: string
          id?: string
          starts_at?: string
          teacher_id?: string
          updated_at?: string
          weekday?: number
        }
        Relationships: [
          {
            foreignKeyName: "teacher_work_hours_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "teacher_work_hours_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      teachers: {
        Row: {
          booking_mode: string
          center_id: string
          created_at: string
          created_by: string | null
          custom_fields: Json
          deleted_at: string | null
          full_name: string
          hourly_rate_tiyin: number | null
          id: string
          is_active: boolean
          phone: string | null
          profile_id: string | null
          specialization: string | null
          updated_at: string
        }
        Insert: {
          booking_mode?: string
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          full_name: string
          hourly_rate_tiyin?: number | null
          id?: string
          is_active?: boolean
          phone?: string | null
          profile_id?: string | null
          specialization?: string | null
          updated_at?: string
        }
        Update: {
          booking_mode?: string
          center_id?: string
          created_at?: string
          created_by?: string | null
          custom_fields?: Json
          deleted_at?: string | null
          full_name?: string
          hourly_rate_tiyin?: number | null
          id?: string
          is_active?: boolean
          phone?: string | null
          profile_id?: string | null
          specialization?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "teachers_booking_mode_fkey"
            columns: ["booking_mode"]
            isOneToOne: false
            referencedRelation: "booking_modes"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "teachers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      telegram_accounts: {
        Row: {
          chat_id: number
          id: string
          linked_at: string
          unlinked_at: string | null
          user_id: string
        }
        Insert: {
          chat_id: number
          id?: string
          linked_at?: string
          unlinked_at?: string | null
          user_id: string
        }
        Update: {
          chat_id?: number
          id?: string
          linked_at?: string
          unlinked_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      telegram_link_codes: {
        Row: {
          code: string
          created_at: string
          expires_at: string
          used_at: string | null
          user_id: string
        }
        Insert: {
          code: string
          created_at?: string
          expires_at: string
          used_at?: string | null
          user_id: string
        }
        Update: {
          code?: string
          created_at?: string
          expires_at?: string
          used_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      waitlist_digest_runs: {
        Row: {
          center_id: string
          day: string
          sent_at: string
        }
        Insert: {
          center_id: string
          day: string
          sent_at?: string
        }
        Update: {
          center_id?: string
          day?: string
          sent_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "waitlist_digest_runs_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      waitlist_entries: {
        Row: {
          center_id: string
          child_birth_date: string
          child_name: string
          comment: string | null
          converted_student_id: string | null
          created_at: string
          decided_at: string | null
          decided_by: string | null
          deleted_at: string | null
          id: string
          offered_at: string | null
          parent_name: string
          parent_phone: string
          preferred_from: string | null
          preferred_to: string | null
          preferred_weekdays: number[] | null
          service_id: string
          status: string
          teacher_id: string | null
          updated_at: string
          withdraw_reason: string | null
        }
        Insert: {
          center_id: string
          child_birth_date: string
          child_name: string
          comment?: string | null
          converted_student_id?: string | null
          created_at?: string
          decided_at?: string | null
          decided_by?: string | null
          deleted_at?: string | null
          id?: string
          offered_at?: string | null
          parent_name: string
          parent_phone: string
          preferred_from?: string | null
          preferred_to?: string | null
          preferred_weekdays?: number[] | null
          service_id: string
          status?: string
          teacher_id?: string | null
          updated_at?: string
          withdraw_reason?: string | null
        }
        Update: {
          center_id?: string
          child_birth_date?: string
          child_name?: string
          comment?: string | null
          converted_student_id?: string | null
          created_at?: string
          decided_at?: string | null
          decided_by?: string | null
          deleted_at?: string | null
          id?: string
          offered_at?: string | null
          parent_name?: string
          parent_phone?: string
          preferred_from?: string | null
          preferred_to?: string | null
          preferred_weekdays?: number[] | null
          service_id?: string
          status?: string
          teacher_id?: string | null
          updated_at?: string
          withdraw_reason?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "waitlist_entries_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "waitlist_entries_service_fk"
            columns: ["service_id", "center_id"]
            isOneToOne: false
            referencedRelation: "services"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "waitlist_entries_status_fkey"
            columns: ["status"]
            isOneToOne: false
            referencedRelation: "waitlist_statuses"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "waitlist_entries_student_fk"
            columns: ["converted_student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "waitlist_entries_student_fk"
            columns: ["converted_student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "students_teacher_view"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "waitlist_entries_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      waitlist_statuses: {
        Row: {
          code: string
          sort: number
          title: string
        }
        Insert: {
          code: string
          sort?: number
          title: string
        }
        Update: {
          code?: string
          sort?: number
          title?: string
        }
        Relationships: []
      }
    }
    Views: {
      cash_by_source: {
        Row: {
          center_id: string | null
          corrections_tiyin: number | null
          month: string | null
          other_tiyin: number | null
          received_tiyin: number | null
          refunded_tiyin: number | null
          source_id: string | null
          spent_tiyin: number | null
          total_tiyin: number | null
          transfers_in_tiyin: number | null
          transfers_out_tiyin: number | null
        }
        Relationships: []
      }
      installments_view: {
        Row: {
          amount_tiyin: number | null
          base_paid_tiyin: number | null
          cancelled_at: string | null
          center_id: string | null
          created_at: string | null
          cumulative_tiyin: number | null
          due_date: string | null
          due_notified_at: string | null
          due_through_tiyin: number | null
          id: string | null
          overdue_notified_at: string | null
          paid_tiyin: number | null
          payer_id: string | null
          plan_id: string | null
          price_tiyin: number | null
          row_remaining_tiyin: number | null
          seq: number | null
          state: string | null
          student_id: string | null
          subscription_id: string | null
          updated_at: string | null
        }
        Relationships: [
          {
            foreignKeyName: "installments_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "installments_plan_fk"
            columns: [
              "plan_id",
              "subscription_id",
              "student_id",
              "payer_id",
              "center_id",
            ]
            isOneToOne: false
            referencedRelation: "installment_plans"
            referencedColumns: [
              "id",
              "subscription_id",
              "student_id",
              "payer_id",
              "center_id",
            ]
          },
          {
            foreignKeyName: "installments_student_payer_fk"
            columns: ["student_id", "payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "student_payers"
            referencedColumns: ["student_id", "payer_id", "center_id"]
          },
          {
            foreignKeyName: "installments_subscription_fk"
            columns: ["subscription_id", "student_id", "center_id"]
            isOneToOne: false
            referencedRelation: "subscriptions"
            referencedColumns: ["id", "student_id", "center_id"]
          },
        ]
      }
      payers_with_stats: {
        Row: {
          center_id: string | null
          children_count: number | null
          created_at: string | null
          email: string | null
          full_name: string | null
          id: string | null
          notes: string | null
          phone: string | null
          phone_alt: string | null
          relation: string | null
        }
        Insert: {
          center_id?: string | null
          children_count?: never
          created_at?: string | null
          email?: string | null
          full_name?: string | null
          id?: string | null
          notes?: string | null
          phone?: string | null
          phone_alt?: string | null
          relation?: string | null
        }
        Update: {
          center_id?: string | null
          children_count?: never
          created_at?: string | null
          email?: string | null
          full_name?: string | null
          id?: string | null
          notes?: string | null
          phone?: string | null
          phone_alt?: string | null
          relation?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "payers_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
        ]
      }
      pending_invitations_view: {
        Row: {
          center_id: string | null
          created_at: string | null
          email: string | null
          expires_at: string | null
          full_name: string | null
          id: string | null
          payer_id: string | null
          payer_name: string | null
          phone: string | null
          role: string | null
          teacher_id: string | null
          token: string | null
        }
        Relationships: [
          {
            foreignKeyName: "invitations_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "invitations_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "invitations_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "invitations_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      revenue_by_month: {
        Row: {
          center_id: string | null
          lessons: number | null
          month: string | null
          revenue_tiyin: number | null
          unlimited_visits: number | null
          unpriced_visits: number | null
          visits: number | null
        }
        Relationships: []
      }
      revenue_by_service: {
        Row: {
          center_id: string | null
          lessons: number | null
          month: string | null
          revenue_tiyin: number | null
          service_id: string | null
          unlimited_visits: number | null
          unpriced_visits: number | null
          visits: number | null
        }
        Relationships: []
      }
      revenue_by_teacher: {
        Row: {
          center_id: string | null
          lessons: number | null
          month: string | null
          revenue_tiyin: number | null
          teacher_id: string | null
          unlimited_visits: number | null
          unpriced_visits: number | null
          visits: number | null
        }
        Relationships: []
      }
      staff_view: {
        Row: {
          center_id: string | null
          email: string | null
          full_name: string | null
          is_active: boolean | null
          joined_at: string | null
          payer_id: string | null
          payer_name: string | null
          role: string | null
          teacher_id: string | null
          user_id: string | null
        }
        Relationships: [
          {
            foreignKeyName: "memberships_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "memberships_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "memberships_payer_fk"
            columns: ["payer_id", "center_id"]
            isOneToOne: false
            referencedRelation: "payers_with_stats"
            referencedColumns: ["id", "center_id"]
          },
          {
            foreignKeyName: "memberships_teacher_fk"
            columns: ["teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
      student_balance: {
        Row: {
          active_subscription_id: string | null
          center_id: string | null
          debt_tiyin: number | null
          ends_at: string | null
          lesson_credit_tiyin: number | null
          lessons_left: number | null
          overdrawn_tiyin: number | null
          state: string | null
          student_id: string | null
          subscription_overdue_payer_id: string | null
          subscription_overdue_tiyin: number | null
        }
        Relationships: []
      }
      students_teacher_view: {
        Row: {
          age_years: number | null
          birth_date: string | null
          center_id: string | null
          full_name: string | null
          gender: string | null
          id: string | null
          notes: string | null
          payer_full_name: string | null
          primary_teacher_id: string | null
          status: string | null
        }
        Insert: {
          age_years?: never
          birth_date?: string | null
          center_id?: string | null
          full_name?: string | null
          gender?: string | null
          id?: string | null
          notes?: string | null
          payer_full_name?: never
          primary_teacher_id?: string | null
          status?: string | null
        }
        Update: {
          age_years?: never
          birth_date?: string | null
          center_id?: string | null
          full_name?: string | null
          gender?: string | null
          id?: string | null
          notes?: string | null
          payer_full_name?: never
          primary_teacher_id?: string | null
          status?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "students_center_id_fkey"
            columns: ["center_id"]
            isOneToOne: false
            referencedRelation: "centers"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "students_primary_teacher_fk"
            columns: ["primary_teacher_id", "center_id"]
            isOneToOne: false
            referencedRelation: "teachers"
            referencedColumns: ["id", "center_id"]
          },
        ]
      }
    }
    Functions: {
      accept_invitation: { Args: { p_token: string }; Returns: string }
      accept_lesson_advance: {
        Args: {
          p_amount_tiyin: number
          p_comment?: string
          p_expected_credit_tiyin: number
          p_paid_on: string
          p_source_id: string
          p_student_id: string
        }
        Returns: string
      }
      accept_lesson_debt_payment: {
        Args: {
          p_amount_tiyin: number
          p_comment?: string
          p_expected_remaining_tiyin: number
          p_paid_on: string
          p_source_id: string
          p_student_id: string
        }
        Returns: string
      }
      accept_subscription_payment: {
        Args: {
          p_amount_tiyin: number
          p_expected_due_tiyin: number
          p_paid_on: string
          p_source_id: string
          p_subscription_id: string
        }
        Returns: string
      }
      ack_events: { Args: { p_ids: number[] }; Returns: number }
      age_years: { Args: { p_birth_date: string }; Returns: number }
      ai_job_begin: { Args: { p_event_id: number }; Returns: Json }
      ai_job_fail: {
        Args: { p_event_id: number; p_reason: string }
        Returns: undefined
      }
      ai_job_finish: { Args: { p_event_id: number }; Returns: undefined }
      ai_model_rates: {
        Args: never
        Returns: {
          in_tiyin_per_m: number
          model: string
          out_tiyin_per_m: number
        }[]
      }
      ai_notes_reserved: {
        Args: { p_center_id: string; p_exclude_event_id?: number }
        Returns: number
      }
      ai_usage_record: {
        Args: {
          p_cost_tiyin: number
          p_event_id: number
          p_kind: string
          p_model: string
          p_rate_note?: string
          p_tokens_in: number
          p_tokens_out: number
        }
        Returns: undefined
      }
      ai_usage_summary: {
        Args: { p_from: string; p_to: string }
        Returns: {
          calls: number
          cost_tiyin: number
          kind: string
          tokens_in: number
          tokens_out: number
        }[]
      }
      ai_write_lesson_note: {
        Args: { p: Json; p_event_id: number }
        Returns: Json
      }
      apply_status_pay_to_marks: {
        Args: { p_dry_run?: boolean; p_from: string; p_status_id: string }
        Returns: Json
      }
      approve_lesson_note: { Args: { p_id: string }; Returns: undefined }
      approve_salary: {
        Args: { p_month: string; p_teacher_id: string }
        Returns: string
      }
      archive_attendance_status: { Args: { p_id: string }; Returns: undefined }
      archive_diagnostic: { Args: { p_id: string }; Returns: boolean }
      archive_discount_reason: { Args: { p_id: string }; Returns: undefined }
      archive_expense_category: { Args: { p_id: string }; Returns: undefined }
      archive_goal: { Args: { p_id: string }; Returns: boolean }
      archive_goal_progress: { Args: { p_id: string }; Returns: boolean }
      archive_homework: { Args: { p_id: string }; Returns: boolean }
      archive_lesson_note: { Args: { p_id: string }; Returns: boolean }
      archive_payment_source: { Args: { p_id: string }; Returns: undefined }
      archive_prosody_assessment: { Args: { p_id: string }; Returns: boolean }
      archive_reading_writing_assessment: {
        Args: { p_id: string }
        Returns: boolean
      }
      archive_saved_filter: { Args: { p_id: string }; Returns: undefined }
      archive_student: { Args: { p_id: string }; Returns: undefined }
      archive_subscription_type: { Args: { p_id: string }; Returns: undefined }
      archive_syllable_assessment: { Args: { p_id: string }; Returns: boolean }
      archive_teacher: { Args: { p_id: string }; Returns: undefined }
      arm_voice_request: {
        Args: { p_chat_id: number; p_token: string }
        Returns: Json
      }
      assert_ai_quota: { Args: { p_center_id: string }; Returns: undefined }
      assert_center_limit: {
        Args: {
          p_center_id: string
          p_current: number
          p_key: string
          p_noun: string
        }
        Returns: undefined
      }
      assert_one_trial_center: {
        Args: { p_self: boolean; p_user_id: string }
        Returns: undefined
      }
      assign_homework: {
        Args: {
          p_conduct_key?: string
          p_due_on?: string
          p_exercise_ids?: string[]
          p_free_text?: string
          p_lesson_id?: string
          p_student_id: string
        }
        Returns: string
      }
      assistant_begin: { Args: never; Returns: Json }
      assistant_finish: {
        Args: {
          p_error?: string
          p_intent?: string
          p_model?: string
          p_request_id: string
          p_status: string
          p_tokens_in?: number
          p_tokens_out?: number
        }
        Returns: Json
      }
      assistant_intents_for: { Args: { p_role: string }; Returns: string[] }
      assistant_questions_reserved: {
        Args: { p_center_id: string }
        Returns: number
      }
      assistant_quota: { Args: never; Returns: Json }
      attendance_pick_subscription_unchecked: {
        Args: {
          p_center: string
          p_day: string
          p_service: string
          p_student: string
        }
        Returns: {
          id: string
          is_frozen: boolean
        }[]
      }
      attendance_subscription_candidates_unchecked: {
        Args: {
          p_center: string
          p_day: string
          p_service: string
          p_student: string
        }
        Returns: {
          created_at: string
          ends_at: string
          id: string
          is_frozen: boolean
        }[]
      }
      backfill_student_payers_history: { Args: never; Returns: undefined }
      backfill_subscription_payments: { Args: never; Returns: undefined }
      book_makeup: {
        Args: { p_credit_id: string; p_lesson_id: string }
        Returns: string
      }
      booking_center_info: {
        Args: { p_slug: string }
        Returns: {
          center_name: string
          horizon_days: number
          is_open: boolean
          services: Json
          step_min: number
          teachers: Json
          timezone: string
        }[]
      }
      booking_free_slots: {
        Args: {
          p_days?: number
          p_from?: string
          p_service_id: string
          p_slug: string
          p_teacher_id: string
        }
        Returns: {
          ends_at: string
          starts_at: string
          teacher_id: string
        }[]
      }
      booking_published: { Args: { p_center_id: string }; Returns: boolean }
      booking_request_payer_match: {
        Args: { p_request_id: string }
        Returns: {
          payer_id: string
          payer_name: string
        }[]
      }
      booking_settings_unchecked: {
        Args: { p_center_id: string }
        Returns: {
          horizon_days: number
          step_min: number
        }[]
      }
      booking_slots_unchecked: {
        Args: {
          p_center_id: string
          p_from: string
          p_service_id: string
          p_teacher_id: string
          p_to: string
        }
        Returns: {
          ends_at: string
          starts_at: string
          teacher_id: string
        }[]
      }
      booking_teacher_busy: {
        Args: { p_date: string; p_slug: string; p_teacher_id: string }
        Returns: {
          ends_at: string
          starts_at: string
        }[]
      }
      bot_arm_action: {
        Args: { p_chat_id: number; p_kind: string; p_lesson_id: string }
        Returns: Json
      }
      bot_assert_writable: {
        Args: { p_center_id: string; p_user: string }
        Returns: undefined
      }
      bot_balance: {
        Args: { p_chat_id: number }
        Returns: {
          center_name: string
          debt_tiyin: number
          full_name: string
          has_subscription: boolean
          lessons_left: number
          overdue_tiyin: number
          student_id: string
        }[]
      }
      bot_balance_center: {
        Args: { p_center: string; p_user: string }
        Returns: {
          debt_tiyin: number
          full_name: string
          has_subscription: boolean
          lessons_left: number
          overdue_tiyin: number
          student_id: string
        }[]
      }
      bot_bind_prompt: {
        Args: { p_chat_id: number; p_message_id: number }
        Returns: undefined
      }
      bot_cash: {
        Args: { p_chat_id: number }
        Returns: {
          center_name: string
          message: string
        }[]
      }
      bot_debts: {
        Args: { p_chat_id: number }
        Returns: {
          center_name: string
          message: string
        }[]
      }
      bot_debts_center: {
        Args: { p_center: string; p_user: string }
        Returns: Json
      }
      bot_lesson_participants: { Args: { p_lesson_id: string }; Returns: Json }
      bot_lesson_rights: {
        Args: { p_lesson_id: string; p_user: string }
        Returns: {
          alive: boolean
          center_id: string
          is_today: boolean
          may_mark: boolean
          may_note: boolean
          started: boolean
          teacher_id: string
        }[]
      }
      bot_mark_attendance: {
        Args: { p_chat_id: number; p_status_id: string }
        Returns: Json
      }
      bot_pick_student: {
        Args: { p_chat_id: number; p_student_id: string }
        Returns: Json
      }
      bot_today: {
        Args: { p_chat_id: number }
        Returns: {
          can_mark: boolean
          can_note: boolean
          center_id: string
          center_name: string
          lesson_id: string
          starts_at: string
          starts_local: string
          teacher_name: string
          title: string
        }[]
      }
      bot_unlink_telegram: { Args: { p_chat_id: number }; Returns: Json }
      bot_voice_pending: {
        Args: { p_lesson_id: string; p_student_id: string }
        Returns: boolean
      }
      bot_write_note: {
        Args: { p_chat_id: number; p_reply_to?: number; p_text: string }
        Returns: Json
      }
      calc_lesson_price: {
        Args: { p_lessons: number; p_price_tiyin: number }
        Returns: number
      }
      calc_salary: {
        Args: { p_month: string; p_teacher_id: string }
        Returns: {
          amount_tiyin: number
          attendance_id: string
          lesson_date: string
          lesson_id: string
          lesson_price_tiyin: number
          model: string
          note: string
          student_id: string
        }[]
      }
      can_finance: { Args: { p_center_id?: string }; Returns: boolean }
      can_front_desk: { Args: { p_center_id?: string }; Returns: boolean }
      can_payments: { Args: { p_center_id?: string }; Returns: boolean }
      cancel_attendance_fee: {
        Args: { p_attendance_id: string; p_reason: string }
        Returns: undefined
      }
      cancel_cash_count: {
        Args: { p_count_id: string; p_reason: string }
        Returns: undefined
      }
      cancel_center_deletion: { Args: never; Returns: undefined }
      cancel_installment_plan: {
        Args: { p_subscription_id: string }
        Returns: number
      }
      cancel_lesson: {
        Args: { p_id: string; p_reason?: string }
        Returns: undefined
      }
      cancel_makeup_booking: {
        Args: { p_booking_id: string }
        Returns: undefined
      }
      cancel_salary_run: {
        Args: { p_month: string; p_teacher_id: string }
        Returns: string
      }
      cancel_series_from: {
        Args: { p_from: string; p_reason?: string; p_series_id: string }
        Returns: number
      }
      cash_after_count: {
        Args: {
          p_at: string
          p_counted_at: string
          p_created_at: string
          p_day_end: string
          p_day_start: string
        }
        Returns: boolean
      }
      cash_balances_unchecked: {
        Args: { p_center_id: string; p_day: string }
        Returns: {
          anchor_on: string
          balance_tiyin: number
          source_id: string
          verified: boolean
        }[]
      }
      cash_count_diffs_unchecked: {
        Args: {
          p_center_id: string
          p_from_day?: string
          p_source_id?: string
          p_to_day?: string
        }
        Returns: {
          count_id: string
          counted_at: string
          counted_on: string
          counted_tiyin: number
          difference_tiyin: number
          expected_tiyin: number
          is_opening: boolean
          source_id: string
        }[]
      }
      cash_count_preview: {
        Args: { p_day?: string; p_source_id: string }
        Returns: {
          day: string
          expected_tiyin: number
          last_count_on: string
          today: string
        }[]
      }
      cash_counts_list: {
        Args: { p_month: string }
        Returns: {
          cancel_reason: string
          cancelled_at: string
          comment: string
          count_id: string
          counted_by_name: string
          counted_by_role: string
          counted_on: string
          counted_tiyin: number
          difference_tiyin: number
          expected_at_count: number
          expected_tiyin: number
          is_opening: boolean
          source_id: string
        }[]
      }
      cash_movements_unchecked: {
        Args: { p_center_id: string; p_from: string; p_until: string }
        Returns: {
          at: string
          created_at: string
          delta: number
          kind: string
          source_id: string
          src: string
        }[]
      }
      cash_report: {
        Args: { p_month: string }
        Returns: {
          closing_tiyin: number
          closing_verified: boolean
          corrections_tiyin: number
          counts_difference_tiyin: number
          last_count_on: string
          opening_adjustment_tiyin: number
          opening_tiyin: number
          opening_verified: boolean
          other_tiyin: number
          received_tiyin: number
          refunded_tiyin: number
          source_id: string
          spent_tiyin: number
          transfers_in_tiyin: number
          transfers_out_tiyin: number
          turnover_tiyin: number
        }[]
      }
      center_ai_notes_used: { Args: { p_center_id: string }; Returns: number }
      center_ai_questions_used: {
        Args: { p_center_id: string }
        Returns: number
      }
      center_ai_receptionist_used: {
        Args: { p_center_id: string }
        Returns: number
      }
      center_deleted_by_platform: {
        Args: { p_center_id: string }
        Returns: boolean
      }
      center_deletion_state: { Args: never; Returns: Json }
      center_has_module: {
        Args: { p_center: string; p_code: string }
        Returns: boolean
      }
      center_limits: { Args: never; Returns: Json }
      center_month_start: { Args: { p_center_id: string }; Returns: string }
      center_notification_enabled: {
        Args: { p_center_id: string; p_event_type: string }
        Returns: boolean
      }
      center_payments_day: {
        Args: { p_center: string; p_day: string }
        Returns: Json
      }
      center_plan_name: { Args: { p_center_id: string }; Returns: string }
      center_timezone: { Args: { p_center_id?: string }; Returns: string }
      center_today: { Args: { p_center_id?: string }; Returns: string }
      center_writable: { Args: { p_center_id: string }; Returns: boolean }
      center_write_state: { Args: { p_center_id: string }; Returns: string }
      change_member_role: {
        Args: { p_role: string; p_user_id: string }
        Returns: undefined
      }
      check_absent_streak: {
        Args: { p_center: string; p_lesson: string; p_student: string }
        Returns: undefined
      }
      claim_events: {
        Args: { p_limit?: number }
        Returns: {
          attempts: number
          center_id: string
          created_at: string
          id: number
          payload: Json
          type: string
        }[]
      }
      clinical_diagnostic_visible: {
        Args: { p_diagnostic_id: string }
        Returns: boolean
      }
      clinical_goal_visible: { Args: { p_goal_id: string }; Returns: boolean }
      clinical_homework_visible: {
        Args: { p_homework_id: string }
        Returns: boolean
      }
      clinical_role_allowed: { Args: { p_role: string }; Returns: boolean }
      clinical_student_visible: {
        Args: { p_student_id: string }
        Returns: boolean
      }
      clinical_teacher_sees: {
        Args: { p_student_id: string }
        Returns: boolean
      }
      clinical_teacher_taught: {
        Args: { p_student_id: string; p_teacher_id: string }
        Returns: boolean
      }
      clinical_visible_to_caller: {
        Args: { p_student_id: string }
        Returns: boolean
      }
      close_month: { Args: { p_month: string }; Returns: undefined }
      complete_lesson: {
        Args: { p?: Json; p_lesson_id: string }
        Returns: undefined
      }
      confirm_booking_request: {
        Args: { p_payer_id?: string; p_request_id: string }
        Returns: {
          lesson_id: string
          student_id: string
        }[]
      }
      confirm_lesson: {
        Args: { p_chat_id: number; p_lesson_id: string; p_student_id: string }
        Returns: boolean
      }
      confirm_lesson_by_event: {
        Args: { p_chat_id: number; p_event_id: number; p_student_id: string }
        Returns: boolean
      }
      cover_lesson_debt: {
        Args: {
          p_count: number
          p_expected_remaining_tiyin: number
          p_subscription_id: string
        }
        Returns: number
      }
      cover_lesson_debt_preview: {
        Args: { p_subscription_id: string }
        Returns: {
          amount_tiyin: number
          can_cover: number
          credit_after_tiyin: number
          debt_lessons_count: number
          remaining_tiyin: number
        }[]
      }
      create_bot_parent_user: { Args: { p_full_name: string }; Returns: string }
      create_center: {
        Args: { p_city?: string; p_kind?: string; p_name: string }
        Returns: string
      }
      create_goal: {
        Args: {
          p_area?: string
          p_sound?: string
          p_stage_id: string
          p_student_id: string
          p_target_date?: string
          p_title: string
        }
        Returns: string
      }
      create_goals_from_diagnostic: {
        Args: { p_diagnostic_id: string; p_sounds: string[] }
        Returns: number
      }
      create_installment_plan: {
        Args: {
          p_expected_remaining_tiyin?: number
          p_first_due?: string
          p_n: number
          p_step_months?: number
          p_subscription_id: string
        }
        Returns: {
          amount_tiyin: number
          base_paid_tiyin: number
          cancelled_at: string
          center_id: string
          created_at: string
          cumulative_tiyin: number
          due_date: string
          due_notified_at: string
          id: string
          overdue_notified_at: string
          paid_tiyin: number
          payer_id: string
          plan_id: string
          price_tiyin: number
          seq: number
          state: string
          student_id: string
          subscription_id: string
          updated_at: string
        }[]
      }
      create_invitation: {
        Args: {
          p_email?: string
          p_full_name?: string
          p_payer_id?: string
          p_phone?: string
          p_role: string
          p_teacher_id?: string
        }
        Returns: {
          invitation_id: string
          payer_created: boolean
          payer_id: string
          teacher_id: string
          token: string
        }[]
      }
      create_lesson_series: {
        Args: { p: Json }
        Returns: {
          lesson_id: string
          starts_at: string
        }[]
      }
      create_lesson_series_preview: {
        Args: { p: Json }
        Returns: {
          conflicts: Json
          day: string
          ends_at: string
          starts_at: string
        }[]
      }
      create_payer_telegram_link: {
        Args: { p_payer_id: string }
        Returns: {
          code: string
          expires_at: string
        }[]
      }
      create_student_with_payer: {
        Args: {
          p_birth_date?: string
          p_full_name: string
          p_funnel_stage?: string
          p_gender?: string
          p_notes?: string
          p_payer_full_name?: string
          p_payer_id?: string
          p_payer_phone?: string
          p_payer_relation?: string
          p_primary_teacher_id?: string
          p_source?: string
        }
        Returns: {
          payer_id: string
          student_id: string
        }[]
      }
      create_telegram_link_code: { Args: never; Returns: string }
      current_center: { Args: never; Returns: string }
      daily_digest: {
        Args: never
        Returns: {
          center_count: number
        }[]
      }
      debt_payers_center: {
        Args: { p_center: string; p_user: string }
        Returns: {
          payer_id: string
        }[]
      }
      debt_reminders_at: { Args: { p_now: string }; Returns: number }
      decline_booking_phone: {
        Args: { p_reason?: string; p_request_id: string }
        Returns: number
      }
      decline_booking_request: {
        Args: { p_reason?: string; p_request_id: string }
        Returns: undefined
      }
      diagnostic_set_details: {
        Args: {
          p_center_id: string
          p_diagnostic_id: string
          p_forms: string[]
          p_referrals: Json
        }
        Returns: undefined
      }
      digest_debt_text: { Args: { p_center: string }; Returns: string }
      emit_clinical_event: {
        Args: { p_center_id: string; p_payload: Json; p_type: string }
        Returns: number
      }
      emit_event: {
        Args: { p_center_id?: string; p_payload?: Json; p_type: string }
        Returns: number
      }
      emit_event_internal: {
        Args: { p_center_id: string; p_payload: Json; p_type: string }
        Returns: number
      }
      emit_event_platform: {
        Args: { p_center_id: string; p_payload: Json; p_type: string }
        Returns: number
      }
      emit_event_unchecked: {
        Args: { p_center_id: string; p_payload: Json; p_type: string }
        Returns: number
      }
      enroll_waitlist_entry: {
        Args: { p_entry_id: string; p_payer_id?: string }
        Returns: string
      }
      event_messages: {
        Args: { p_event_id: number }
        Returns: {
          action: Json
          channel: string
          chat_id: number
          message: string
          recipient_user_id: string
          subject_id: string
        }[]
      }
      exercise_is_specialist_only: {
        Args: { p_tags: string[] }
        Returns: boolean
      }
      export_attendance: {
        Args: { p_from: string; p_to: string }
        Returns: {
          deducted: boolean
          group_name: string
          is_present: boolean
          lesson_date: string
          lesson_status: string
          lesson_time: string
          paid_teacher_name: string
          pays_teacher: boolean
          price_tiyin: number
          service_name: string
          status_name: string
          student_name: string
          teacher_name: string
        }[]
      }
      export_center_audit: {
        Args: { p_from: string; p_to: string }
        Returns: Json
      }
      export_center_excluded_tables: {
        Args: never
        Returns: {
          reason: string
          table_name: string
        }[]
      }
      export_center_info: { Args: never; Returns: Json }
      export_center_lookups: { Args: never; Returns: Json }
      export_center_predicate: { Args: { p_table: string }; Returns: string }
      export_center_table: { Args: { p_table: string }; Returns: Json }
      export_center_tables: {
        Args: never
        Returns: {
          table_name: string
        }[]
      }
      export_debts: {
        Args: never
        Returns: {
          lessons_debt_tiyin: number
          payer_name: string
          payer_phone: string
          student_name: string
          student_status: string
          subscriptions_unpaid_tiyin: number
        }[]
      }
      export_payments: {
        Args: { p_from: string; p_to: string }
        Returns: {
          amount_tiyin: number
          comment: string
          kind: string
          paid_on: string
          paid_time: string
          payer_name: string
          payer_phone: string
          source_name: string
          student_name: string
          subscription_type: string
        }[]
      }
      export_salary_details: {
        Args: { p_month: string }
        Returns: {
          amount_tiyin: number
          approved: boolean
          lesson_date: string
          lesson_price_tiyin: number
          model: string
          note: string
          teacher_name: string
        }[]
      }
      export_salary_summary: {
        Args: { p_month: string }
        Returns: {
          adjustments_tiyin: number
          approved: boolean
          approved_on: string
          calc_tiyin: number
          teacher_name: string
          total_tiyin: number
        }[]
      }
      extend_subscription: {
        Args: {
          p_amount_tiyin: number
          p_months: number
          p_payment_id: string
          p_plan: string
          p_receipt_received?: boolean
        }
        Returns: Json
      }
      fail_events: {
        Args: { p_error?: string; p_ids: number[] }
        Returns: number
      }
      find_payer_by_phone: {
        Args: { p_phone: string }
        Returns: {
          children_count: number
          full_name: string
          id: string
          phone: string
          relation: string
        }[]
      }
      format_som: { Args: { p_tiyin: number }; Returns: string }
      freeze_subscription: {
        Args: { p_from: string; p_id: string; p_to?: string }
        Returns: undefined
      }
      funnel_stage_rank: { Args: { p_code: string }; Returns: number }
      funnel_stuck: {
        Args: { p_days?: number }
        Returns: {
          days_on_stage: number
          full_name: string
          payer_phone: string
          stage: string
          stage_name: string
          student_id: string
        }[]
      }
      funnel_summary: { Args: { p_from: string; p_to: string }; Returns: Json }
      global_search: {
        Args: { p_limit?: number; p_query?: string }
        Returns: {
          extra: string
          id: string
          kind: string
          rank: number
          starts_at: string
          status: string
          subtitle: string
          title: string
          week_start: string
        }[]
      }
      goal_suggestions: {
        Args: { p_diagnostic_id: string }
        Returns: {
          already_active: boolean
          existing_stage_title: string
          existing_status: string
          sound: string
          sound_status: string
          stage_id: string
          stage_title: string
          title: string
        }[]
      }
      has_feature: { Args: { p_feature: string }; Returns: boolean }
      has_module: { Args: { p_code: string }; Returns: boolean }
      import_name_key: { Args: { p: string }; Returns: string }
      import_students: {
        Args: { p_dry_run?: boolean; p_funnel_stage?: string; p_rows: Json }
        Returns: Json
      }
      installment_plans_cancel_live: {
        Args: { p_subscription_id: string }
        Returns: number
      }
      installments_notify: {
        Args: never
        Returns: {
          due_count: number
          overdue_count: number
        }[]
      }
      invitation_preview: {
        Args: { p_token: string }
        Returns: {
          center_name: string
          role: string
          valid: boolean
        }[]
      }
      is_member: { Args: { p_center_id: string }; Returns: boolean }
      is_platform_admin: { Args: never; Returns: boolean }
      lesson_advance_block_unchecked: {
        Args: { p_center_id: string; p_student_id: string }
        Returns: string
      }
      lesson_advance_preview: {
        Args: { p_student_id: string }
        Returns: {
          block_reason: string
          credit_tiyin: number
        }[]
      }
      lesson_attendance_balances: {
        Args: { p_lesson_id: string }
        Returns: {
          kind: string
          lessons_left: number
          numbers: boolean
          price_tiyin: number
          student_id: string
        }[]
      }
      lesson_debt_account: {
        Args: never
        Returns: {
          accrued_tiyin: number
          credit_tiyin: number
          debt_tiyin: number
          overdrawn_gross_tiyin: number
          overdrawn_tiyin: number
          paid_tiyin: number
          remaining_tiyin: number
          student_id: string
          written_off_tiyin: number
        }[]
      }
      lesson_debt_accounts_unchecked: {
        Args: { p_center_id: string; p_student_id?: string }
        Returns: {
          accrued_tiyin: number
          credit_tiyin: number
          debt_tiyin: number
          overdrawn_gross_tiyin: number
          overdrawn_tiyin: number
          paid_tiyin: number
          remaining_tiyin: number
          student_id: string
          written_off_tiyin: number
        }[]
      }
      lesson_debt_cover_plan: {
        Args: { p_subscription_id: string }
        Returns: {
          attendance_id: string
          lesson_id: string
          price_tiyin: number
        }[]
      }
      lesson_debt_lock: { Args: { p_student_id: string }; Returns: undefined }
      lesson_reminder_day: {
        Args: { p_now: string; p_starts_at: string; p_tz: string }
        Returns: string
      }
      lesson_reminders: {
        Args: never
        Returns: {
          sent_count: number
        }[]
      }
      lesson_reminders_at: { Args: { p_now: string }; Returns: number }
      lesson_slot_conflicts: {
        Args: {
          p_center: string
          p_ends: string
          p_exclude_id?: string
          p_group: string
          p_room: string
          p_starts: string
          p_student: string
          p_teacher: string
        }
        Returns: Json
      }
      link_parent_payer: {
        Args: { p_payer_id?: string; p_user_id: string }
        Returns: undefined
      }
      link_payer_telegram: {
        Args: { p_chat_id: number; p_code: string; p_tg_name?: string }
        Returns: Json
      }
      link_telegram: {
        Args: { p_chat_id: number; p_code: string }
        Returns: string
      }
      log_speech_card_opened: {
        Args: { p_student_id: string }
        Returns: undefined
      }
      makeup_lesson_options: {
        Args: { p_credit_id: string }
        Returns: {
          ends_at: string
          free_places: number
          lesson_id: string
          starts_at: string
          teacher_name: string
          title: string
        }[]
      }
      makeup_policy_live: {
        Args: { p_center: string }
        Returns: {
          center_id: string
          created_at: string
          created_by: string | null
          disabled_at: string | null
          id: string
          per_subscription_limit: number | null
          updated_at: string
          valid_days: number
        }
        SetofOptions: {
          from: "*"
          to: "makeup_policies"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      mark_attendance: {
        Args: {
          p_comment?: string
          p_lesson_id: string
          p_status_code?: string
          p_student_id: string
        }
        Returns: string
      }
      mark_attendance_bulk: {
        Args: { p: Json; p_lesson_id: string }
        Returns: number
      }
      mark_lesson_status: {
        Args: { p_lesson_id: string; p_notes?: string; p_status: string }
        Returns: undefined
      }
      module_available: {
        Args: { p_center: string; p_code: string }
        Returns: boolean
      }
      module_denied_text: {
        Args: { p_center: string; p_code: string }
        Returns: string
      }
      module_guarded_tables: {
        Args: never
        Returns: {
          insert_only: boolean
          module_code: string
          table_name: string
        }[]
      }
      module_min_plan_name: { Args: { p_code: string }; Returns: string }
      module_override_active: {
        Args: { p_center: string; p_code: string; p_mode: string }
        Returns: boolean
      }
      module_state: {
        Args: never
        Returns: {
          enabled: boolean
          min_plan_name: string
          module_code: string
          sellable: boolean
          source: string
          title: string
          until: string
        }[]
      }
      module_visible: { Args: { p_code: string }; Returns: boolean }
      month_open_lessons_count: { Args: { p_month: string }; Returns: number }
      my_memberships: {
        Args: never
        Returns: {
          center_id: string
          center_name: string
          deleted: boolean
          role: string
        }[]
      }
      my_payer_id: { Args: never; Returns: string }
      my_role: { Args: never; Returns: string }
      my_teacher_id: { Args: never; Returns: string }
      normalize_kg_phone: { Args: { p_phone: string }; Returns: string }
      notification_admin_targets: {
        Args: { p_center_id: string; p_event_type: string }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      notification_begin: {
        Args: {
          p_channel: string
          p_event_id: number
          p_recipient: string
          p_subject_id?: string
        }
        Returns: string
      }
      notification_finish: {
        Args: {
          p_error?: string
          p_id: string
          p_status: string
          p_text?: string
        }
        Returns: boolean
      }
      notification_front_desk_targets: {
        Args: { p_center_id: string; p_event_type: string }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      notification_homework_recipients: {
        Args: { p_center_id: string; p_homework_id: string }
        Returns: {
          user_id: string
        }[]
      }
      notification_homework_targets: {
        Args: {
          p_center_id: string
          p_event_type: string
          p_homework_id: string
        }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      notification_platform_targets: {
        Args: { p_event_type: string }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      notification_schedules: {
        Args: never
        Returns: {
          debt_reminders: number
          period_reminders: number
          teacher_schedules: number
          waitlist_digests: number
        }[]
      }
      notification_skip: {
        Args: { p_event_id: number; p_reason: string }
        Returns: string
      }
      notification_targets: {
        Args: { p_center_id: string; p_event_type: string; p_payer_id: string }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      notification_user_targets: {
        Args: { p_center_id: string; p_event_type: string; p_user_id: string }
        Returns: {
          channel: string
          chat_id: number
          template_text: string
          user_id: string
        }[]
      }
      offer_waitlist_entry: { Args: { p_entry_id: string }; Returns: undefined }
      parent_exercise_ids: { Args: never; Returns: string[] }
      parent_of_lesson: { Args: { p_lesson_id: string }; Returns: boolean }
      parent_of_student: { Args: { p_student_id: string }; Returns: boolean }
      pay_installment: {
        Args: {
          p_comment?: string
          p_expected_amount_tiyin: number
          p_installment_id: string
          p_paid_on?: string
          p_source_id: string
        }
        Returns: string
      }
      pay_salary: {
        Args: {
          p_amount_tiyin: number
          p_comment?: string
          p_expected_due_tiyin: number
          p_month: string
          p_paid_on: string
          p_source_id: string
          p_teacher_id: string
        }
        Returns: string
      }
      payer_display_name: { Args: { p_payer_id: string }; Returns: string }
      payer_money_summary: {
        Args: { p_payer_id: string }
        Returns: {
          credit_tiyin: number
          lesson_debt_tiyin: number
          next_due_date: string
          next_due_tiyin: number
          overdue_tiyin: number
          student_id: string
          unpaid_tiyin: number
        }[]
      }
      payer_telegram_linked: { Args: { p_payer_id: string }; Returns: boolean }
      payer_telegram_status: { Args: { p_payer_id: string }; Returns: Json }
      payers_brief: {
        Args: never
        Returns: {
          center_id: string
          created_at: string
          email: string
          full_name: string
          id: string
          phone: string
          phone_alt: string
          relation: string
        }[]
      }
      payments_day_summary: { Args: { p_day: string }; Returns: Json }
      period_subscription_reminders_at: {
        Args: { p_now: string }
        Returns: number
      }
      plan_limit: {
        Args: { p_center_id: string; p_key: string }
        Returns: number
      }
      plan_switch_days: {
        Args: {
          p_new_price: number
          p_old_price: number
          p_remaining_days: number
        }
        Returns: number
      }
      platform_center_actions_recent: {
        Args: { p_limit?: number }
        Returns: {
          action: string
          center_id: string
          center_name: string
          center_timezone: string
          created_at: string
          created_by_email: string
          details: Json
          id: string
          reason: string
        }[]
      }
      platform_center_health: {
        Args: never
        Returns: {
          age_days: number
          ai_cost_tiyin_month: number
          attendance_7d: number
          center_id: string
          days_left: number
          gifted: boolean
          is_trial: boolean
          last_activity_at: string
          lessons_done_30d: number
          lessons_done_7d: number
          list_price_tiyin: number
          name: string
          on_paid_plan: boolean
          open_claims: number
          parents_tg: number
          parents_web: number
          payers_total: number
          payments_7d: number
          plan: string
          plan_name: string
          receptionist_turns_month: number
          risk: string
          risk_reasons: string[]
          staff_active_7d: number
          staff_telegram: number
          staff_total: number
          students_active: number
          write_state: string
        }[]
      }
      platform_center_modules: {
        Args: { p_center_id: string }
        Returns: {
          enabled: boolean
          in_plan: boolean
          module_code: string
          override_expired: boolean
          override_mode: string
          override_until: string
          sellable: boolean
          title: string
        }[]
      }
      platform_centers: {
        Args: never
        Returns: {
          center_id: string
          created_at: string
          days_left: number
          is_trial: boolean
          last_confirmed_at: string
          name: string
          no_date: boolean
          open_claims: number
          owner_email: string
          plan: string
          plan_name: string
          slug: string
          students: number
          teachers: number
          until: string
          until_text: string
          writable: boolean
        }[]
      }
      platform_clear_module_override: {
        Args: { p_center_id: string; p_module: string; p_reason: string }
        Returns: undefined
      }
      platform_create_center: {
        Args: {
          p_city?: string
          p_kind?: string
          p_name: string
          p_owner_email: string
        }
        Returns: string
      }
      platform_day_end: {
        Args: { p_center_id: string; p_day: string }
        Returns: string
      }
      platform_delete_center: {
        Args: { p_center_id: string; p_confirm_name: string; p_reason: string }
        Returns: undefined
      }
      platform_deleted_centers: {
        Args: never
        Returns: {
          center_id: string
          center_timezone: string
          deleted_at: string
          deletion_source: string
          name: string
          owner_email: string
          plan: string
          slug: string
        }[]
      }
      platform_extend_trial: {
        Args: {
          p_center_id: string
          p_expected_until: string
          p_reason: string
          p_until: string
        }
        Returns: Json
      }
      platform_gifted_since_payment: {
        Args: { p_center_id: string }
        Returns: boolean
      }
      platform_grant_subscription: {
        Args: {
          p_allow_shorten?: boolean
          p_center_id: string
          p_expected_until: string
          p_plan: string
          p_reason: string
          p_until: string
        }
        Returns: Json
      }
      platform_open_payments: {
        Args: never
        Returns: {
          center_id: string
          center_name: string
          center_plan: string
          center_timezone: string
          center_until: string
          center_until_text: string
          claimed_amount_tiyin: number
          claimed_months: number
          claimed_plan: string
          created_at: string
          note: string
          payment_id: string
          source: string
          submitted_by_email: string
        }[]
      }
      platform_payment_amount: {
        Args: { p_months: number; p_price_tiyin: number }
        Returns: number
      }
      platform_payment_preview: {
        Args: {
          p_amount_tiyin?: number
          p_months?: number
          p_payment_id: string
          p_plan?: string
        }
        Returns: {
          converted_days: number
          current_plan: string
          current_until: string
          excess_days: number
          excess_tiyin: number
          new_until: string
          remaining_days: number
          switching: boolean
        }[]
      }
      platform_prepay_discount_pct: {
        Args: { p_months: number }
        Returns: number
      }
      platform_reason: { Args: { p_reason: string }; Returns: string }
      platform_restore_center: {
        Args: { p_center_id: string; p_reason: string }
        Returns: undefined
      }
      platform_set_module_override: {
        Args: {
          p_center_id: string
          p_mode: string
          p_module: string
          p_reason: string
          p_until?: string
        }
        Returns: undefined
      }
      platform_summary: { Args: never; Returns: Json }
      platform_switch_calc: {
        Args: {
          p_amount_tiyin: number
          p_center_id: string
          p_months: number
          p_plan: string
        }
        Returns: {
          converted_days: number
          excess_days: number
          excess_tiyin: number
          new_month_tiyin: number
          new_until: string
          old_month_tiyin: number
          remaining_days: number
          switching: boolean
        }[]
      }
      preview_message: {
        Args: { p_text: string; p_vars?: Json }
        Returns: string
      }
      readonly_guard_exempt_tables: {
        Args: never
        Returns: {
          reason: string
          table_name: string
        }[]
      }
      rebuild_lesson_participants: {
        Args: { p_lesson_id: string }
        Returns: undefined
      }
      recalc_subscription_paid: {
        Args: { p_subscription_id: string }
        Returns: undefined
      }
      recalc_subscription_usage: {
        Args: { p_subscription_id: string }
        Returns: undefined
      }
      receptionist_assert_bot: { Args: { p_chat: number }; Returns: undefined }
      receptionist_available: { Args: { p_center: string }; Returns: boolean }
      receptionist_begin: {
        Args: { p_chat: number; p_text: string; p_tg_message_id: number }
        Returns: Json
      }
      receptionist_book: {
        Args: {
          p_chat: number
          p_child: string
          p_parent: string
          p_phone: string
          p_service: string
          p_starts_at: string
          p_teacher: string
        }
        Returns: string
      }
      receptionist_consent: {
        Args: { p_chat: number; p_slug: string }
        Returns: Json
      }
      receptionist_finish: {
        Args: {
          p_intent?: string
          p_model?: string
          p_reply: string
          p_tokens_in?: number
          p_tokens_out?: number
          p_turn: string
          p_used_model?: boolean
        }
        Returns: boolean
      }
      receptionist_handoff: {
        Args: { p_chat: number; p_reason?: string }
        Returns: boolean
      }
      receptionist_handoff_intents: { Args: never; Returns: string[] }
      receptionist_handoff_internal: {
        Args: {
          p_chat: Database["public"]["Tables"]["receptionist_chats"]["Row"]
          p_reason: string
        }
        Returns: undefined
      }
      receptionist_live_chat: {
        Args: { p_chat: number }
        Returns: {
          booking_request_id: string | null
          center_id: string
          closed_at: string | null
          consent_at: string
          created_at: string
          deleted_at: string | null
          handed_off_at: string | null
          handoff_reason: string | null
          id: string
          last_message_at: string
          state: string
          updated_at: string
        }
        SetofOptions: {
          from: "*"
          to: "receptionist_chats"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      receptionist_open: {
        Args: { p_chat: number; p_slug: string }
        Returns: Json
      }
      receptionist_outbox_claim: {
        Args: never
        Returns: {
          message_id: string
          telegram_chat_id: number
          text: string
        }[]
      }
      receptionist_outbox_done: {
        Args: { p_message: string }
        Returns: undefined
      }
      receptionist_prices: {
        Args: { p_chat: number }
        Returns: {
          name: string
          price: string
          service_id: string
        }[]
      }
      receptionist_redact: { Args: never; Returns: number }
      receptionist_reply: {
        Args: { p_chat: string; p_text: string }
        Returns: string
      }
      receptionist_return: { Args: { p_chat: string }; Returns: undefined }
      receptionist_slots: {
        Args: {
          p_chat: number
          p_days?: number
          p_from?: string
          p_service: string
          p_teacher: string
        }
        Returns: {
          ends_at: string
          starts_at: string
          teacher_id: string
        }[]
      }
      receptionist_staff_chat: {
        Args: { p_chat: string }
        Returns: {
          booking_request_id: string | null
          center_id: string
          closed_at: string | null
          consent_at: string
          created_at: string
          deleted_at: string | null
          handed_off_at: string | null
          handoff_reason: string | null
          id: string
          last_message_at: string
          state: string
          updated_at: string
        }
        SetofOptions: {
          from: "*"
          to: "receptionist_chats"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      receptionist_stop: { Args: { p_chat: number }; Returns: boolean }
      receptionist_take: { Args: { p_chat: string }; Returns: undefined }
      receptionist_unanswered: { Args: never; Returns: number }
      receptionist_unanswered_at: { Args: { p_now: string }; Returns: number }
      record_cash_count: {
        Args: {
          p_comment?: string
          p_count_key: string
          p_counted_on: string
          p_counted_tiyin: number
          p_expected_tiyin: number
          p_source_id: string
        }
        Returns: {
          count_id: string
          difference_tiyin: number
          is_opening: boolean
        }[]
      }
      record_cash_transfer: {
        Args: {
          p_amount_tiyin: number
          p_comment?: string
          p_from_source_id: string
          p_to_source_id: string
          p_transfer_key: string
          p_transferred_on?: string
        }
        Returns: string
      }
      record_center_export: { Args: never; Returns: number }
      record_diagnostic: {
        Args: {
          p_clinical_forms?: string[]
          p_conclusion?: string
          p_conclusion_code?: string
          p_date?: string
          p_referrals?: Json
          p_sounds?: Json
          p_speech_areas?: Json
          p_student_id: string
          p_teacher_id?: string
        }
        Returns: string
      }
      record_expense: {
        Args: {
          p_amount_tiyin: number
          p_category_id: string
          p_comment?: string
          p_kind?: string
          p_paid_on?: string
          p_source_id?: string
        }
        Returns: string
      }
      record_goal_progress: {
        Args: {
          p_conduct_key?: string
          p_date?: string
          p_goal_id: string
          p_lesson_id?: string
          p_note?: string
          p_score: number
        }
        Returns: string
      }
      record_payment: {
        Args: {
          p_amount_tiyin: number
          p_comment?: string
          p_kind?: string
          p_paid_at?: string
          p_paid_on?: string
          p_payer_id: string
          p_source_id?: string
          p_student_id?: string
          p_subscription_id?: string
        }
        Returns: string
      }
      record_payment_core: {
        Args: {
          p_amount_tiyin: number
          p_comment: string
          p_covers_lesson_debt: boolean
          p_kind: string
          p_paid_at: string
          p_paid_on: string
          p_payer_id: string
          p_source_id: string
          p_student_id: string
          p_subscription_id: string
        }
        Returns: string
      }
      record_prosody_assessment: {
        Args: {
          p_breathing?: string
          p_conclusion?: string
          p_date?: string
          p_intonation?: string
          p_logical_stress?: string
          p_rhythm?: string
          p_student_id: string
          p_teacher_id?: string
          p_tempo?: string
          p_voice?: string
        }
        Returns: string
      }
      record_reading_writing_assessment: {
        Args: {
          p_conclusion?: string
          p_date?: string
          p_reading_comprehension?: string
          p_reading_errors?: string[]
          p_reading_method?: string
          p_reading_pace?: string
          p_student_id: string
          p_teacher_id?: string
          p_writing_errors?: string[]
          p_writing_quality?: string
        }
        Returns: string
      }
      record_salary_adjustment: {
        Args: {
          p_amount_tiyin: number
          p_month: string
          p_reason: string
          p_teacher_id: string
        }
        Returns: string
      }
      record_syllable_assessment: {
        Args: {
          p_affected_classes?: string[]
          p_conclusion?: string
          p_date?: string
          p_error_types?: string[]
          p_student_id: string
          p_teacher_id?: string
        }
        Returns: string
      }
      refund_calc: { Args: { p_id: string }; Returns: number }
      refund_calc_unchecked: { Args: { p_id: string }; Returns: number }
      refund_lesson_debt_credit: {
        Args: {
          p_amount_tiyin: number
          p_expected_credit_tiyin: number
          p_paid_on: string
          p_source_id: string
          p_student_id: string
        }
        Returns: string
      }
      refund_subscription: {
        Args: {
          p_expected_payout_tiyin: number
          p_expected_tiyin: number
          p_id: string
          p_source_id?: string
        }
        Returns: number
      }
      reject_platform_payment: {
        Args: { p_payment_id: string; p_reason: string }
        Returns: undefined
      }
      release_stale_claims: { Args: { p_older_than?: string }; Returns: number }
      render_template: {
        Args: { p_text: string; p_vars: Json }
        Returns: string
      }
      reopen_month: { Args: { p_month: string }; Returns: undefined }
      repair_center_scoped_refs: { Args: never; Returns: undefined }
      report_period_check: {
        Args: { p_from: string; p_to: string }
        Returns: undefined
      }
      report_voice_note: {
        Args: { p_chat_id: number; p_duration?: number; p_file_id: string }
        Returns: Json
      }
      request_center_deletion: {
        Args: { p_confirm_name: string }
        Returns: undefined
      }
      request_voice_note: {
        Args: { p_lesson_id: string; p_student_id: string }
        Returns: string
      }
      reschedule_lesson: {
        Args: { p_ends_at: string; p_lesson_id: string; p_starts_at: string }
        Returns: undefined
      }
      reset_message_template: {
        Args: { p_channel: string; p_event_type: string }
        Returns: boolean
      }
      resolve_template: {
        Args: { p_center_id: string; p_channel: string; p_event_type: string }
        Returns: {
          message_text: string
          should_send: boolean
        }[]
      }
      restore_attendance_fee: {
        Args: { p_attendance_id: string }
        Returns: undefined
      }
      restore_attendance_status: { Args: { p_id: string }; Returns: undefined }
      restore_discount_reason: { Args: { p_id: string }; Returns: undefined }
      restore_expense_category: { Args: { p_id: string }; Returns: undefined }
      restore_payment_source: { Args: { p_id: string }; Returns: undefined }
      restore_student: { Args: { p_id: string }; Returns: undefined }
      restore_subscription_type: { Args: { p_id: string }; Returns: undefined }
      restore_teacher: { Args: { p_id: string }; Returns: undefined }
      revenue_facts: {
        Args: never
        Returns: {
          center_id: string
          lesson_id: string
          paid_teacher_id: string
          price_tiyin: number
          service_id: string
          starts_at: string
          subscription_id: string
        }[]
      }
      review_homework: {
        Args: { p_id: string; p_teacher_feedback?: string }
        Returns: undefined
      }
      revoke_membership: { Args: { p_user_id: string }; Returns: undefined }
      role_in: { Args: { p_center_id: string }; Returns: string }
      ru_month_year: { Args: { p_date: string }; Returns: string }
      salary_expense_category_unchecked: {
        Args: { p_center_id: string }
        Returns: string
      }
      salary_summary: {
        Args: { p_month: string }
        Returns: {
          adjustments_tiyin: number
          approved_at: string
          approved_run_id: string
          calc_tiyin: number
          cancelled_runs: number
          due_tiyin: number
          paid_tiyin: number
          teacher_id: string
          total_tiyin: number
        }[]
      }
      salary_totals_unchecked: {
        Args: { p_center_id: string; p_month: string; p_teacher_id?: string }
        Returns: {
          adjustments_tiyin: number
          approved_at: string
          approved_run_id: string
          calc_tiyin: number
          cancelled_runs: number
          due_tiyin: number
          paid_tiyin: number
          teacher_id: string
          total_tiyin: number
        }[]
      }
      save_exercise: {
        Args: {
          p_age_from?: number
          p_age_to?: number
          p_area?: string
          p_id?: string
          p_instructions?: string
          p_is_active?: boolean
          p_media_url?: string
          p_sound?: string
          p_stage_code?: string
          p_tags?: string[]
          p_title: string
        }
        Returns: string
      }
      save_filter: {
        Args: { p_name: string; p_page: string; p_params: Json }
        Returns: string
      }
      saved_filter_pages: { Args: never; Returns: string[] }
      saved_filter_params_ok: {
        Args: { p_page: string; p_params: Json }
        Returns: boolean
      }
      seed_attendance_statuses: {
        Args: { p_center_id: string }
        Returns: undefined
      }
      seed_discount_reasons: {
        Args: { p_center_id: string }
        Returns: undefined
      }
      seed_expense_categories: {
        Args: { p_center_id: string }
        Returns: undefined
      }
      seed_goal_stages: { Args: { p_center_id: string }; Returns: undefined }
      seed_payment_sources: {
        Args: { p_center_id: string }
        Returns: undefined
      }
      sell_subscription: {
        Args: {
          p_discount_reason_id?: string
          p_price_tiyin?: number
          p_starts_at?: string
          p_student_id: string
          p_type_id: string
        }
        Returns: string
      }
      sell_subscription_paid: {
        Args: {
          p_discount_reason_id?: string
          p_expected_remaining_tiyin?: number
          p_first_due?: string
          p_installments?: number
          p_paid_on?: string
          p_paid_tiyin?: number
          p_price_tiyin?: number
          p_sale_key: string
          p_source_id?: string
          p_starts_at?: string
          p_step_months?: number
          p_student_id: string
          p_type_id: string
        }
        Returns: {
          amount_tiyin: number
          due_date: string
          payment_id: string
          seq: number
          subscription_id: string
        }[]
      }
      send_monthly_report: {
        Args: {
          p_comment?: string
          p_force?: boolean
          p_month: string
          p_student_id: string
        }
        Returns: Json
      }
      series_dates: {
        Args: { p: Json }
        Returns: {
          day: string
          ends_at: string
          starts_at: string
        }[]
      }
      set_booking_enabled: { Args: { p_enabled: boolean }; Returns: undefined }
      set_booking_settings: {
        Args: { p_horizon_days: number; p_step_min: number }
        Returns: undefined
      }
      set_center_kind: { Args: { p_kind: string }; Returns: undefined }
      set_center_module: {
        Args: { p_code: string; p_enabled: boolean }
        Returns: undefined
      }
      set_default_attendance_status: {
        Args: { p_id: string }
        Returns: undefined
      }
      set_funnel_stage: {
        Args: {
          p_cause?: string
          p_is_service?: boolean
          p_student_id: string
          p_to_stage: string
        }
        Returns: undefined
      }
      set_goal_status: {
        Args: { p_id: string; p_status: string }
        Returns: undefined
      }
      set_makeup_policy: {
        Args: { p_limit?: number; p_valid_days: number }
        Returns: undefined
      }
      set_student_anamnesis: {
        Args: {
          p_expected_updated_at?: string
          p_fields: Json
          p_student_id: string
        }
        Returns: string
      }
      set_student_articulation: {
        Args: {
          p_expected_updated_at?: string
          p_fields: Json
          p_student_id: string
        }
        Returns: string
      }
      set_subscription_type_services: {
        Args: { p_service_ids: string[]; p_type_id: string }
        Returns: undefined
      }
      set_teacher_booking: {
        Args: { p_intervals?: Json; p_mode: string; p_teacher_id: string }
        Returns: Json
      }
      slugify: { Args: { p_text: string }; Returns: string }
      student_alive: { Args: { p_student_id: string }; Returns: boolean }
      student_attendance_brief: {
        Args: { p_from: string; p_student_id: string; p_to: string }
        Returns: {
          counts_absence: boolean
          lesson_at: string
          status_name: string
        }[]
      }
      student_balance_pick: {
        Args: { p_student_id: string }
        Returns: {
          ends_at: string
          lesson_price_tiyin: number
          state: string
          subscription_id: string
        }[]
      }
      student_balance_picks: {
        Args: never
        Returns: {
          ends_at: string
          lessons_left: number
          state: string
          student_id: string
          subscription_id: string
        }[]
      }
      student_conclusions: {
        Args: never
        Returns: {
          conclusion_code: string
          conclusion_name: string
          date: string
          student_id: string
        }[]
      }
      student_debt_page: {
        Args: never
        Returns: {
          active_subscription_id: string
          debt_tiyin: number
          full_name: string
          last_lesson_at: string
          lessons_left: number
          next_lesson_at: string
          overdrawn_tiyin: number
          overdue_payer_id: string
          overdue_payer_name: string
          overdue_payer_phone: string
          overdue_tiyin: number
          payer_id: string
          payer_name: string
          payer_phone: string
          sort_tiyin: number
          student_id: string
          zero_left: boolean
        }[]
      }
      student_debt_problems: {
        Args: never
        Returns: {
          active_subscription_id: string
          debt_tiyin: number
          full_name: string
          lessons_left: number
          overdrawn_tiyin: number
          overdue_payer_id: string
          overdue_tiyin: number
          payer_id: string
          sort_tiyin: number
          student_id: string
          zero_left: boolean
        }[]
      }
      student_debt_summary: { Args: { p_top?: number }; Returns: Json }
      student_debts: {
        Args: never
        Returns: {
          debt_tiyin: number
          student_id: string
        }[]
      }
      student_diagnostics_brief: {
        Args: { p_student_id: string }
        Returns: {
          conclusion: string
          conclusion_name: string
          date: string
          id: string
          teacher_name: string
        }[]
      }
      student_goal_dynamics_brief: {
        Args: { p_from: string; p_student_id: string; p_to: string }
        Returns: {
          goal_id: string
          points: number
          score_first: number
          score_last: number
          stage_title: string
          title: string
        }[]
      }
      student_goals_brief: {
        Args: { p_student_id: string }
        Returns: {
          area: string
          id: string
          last_score: number
          sound: string
          stage_sort: number
          stage_title: string
          status: string
          target_date: string
          title: string
          trend: string
        }[]
      }
      student_makeups: {
        Args: { p_student_id: string }
        Returns: {
          booked_starts_at: string
          booking_id: string
          credit_id: string
          expires_on: string
          missed_on: string
          service_name: string
          status: string
          used_on: string
        }[]
      }
      student_monthly_report: {
        Args: { p_month: string; p_student_id: string }
        Returns: Json
      }
      student_notes_brief: {
        Args: { p_student_id: string }
        Returns: {
          id: string
          lesson_at: string
          lesson_id: string
          parent_summary: string
        }[]
      }
      student_primary_teacher: {
        Args: { p_student_id: string }
        Returns: boolean
      }
      student_subscription_badge: {
        Args: { p_student_id: string }
        Returns: string
      }
      student_subscriptions_overdue: {
        Args: never
        Returns: {
          overdue_tiyin: number
          payer_id: string
          student_id: string
        }[]
      }
      students_at_risk: { Args: { p_top?: number }; Returns: Json }
      students_brief: {
        Args: never
        Returns: {
          birth_date: string
          center_id: string
          created_at: string
          full_name: string
          id: string
          payer_id: string
          primary_teacher_id: string
          status: string
        }[]
      }
      submit_booking_request: {
        Args: {
          p_child_name: string
          p_parent_name: string
          p_parent_phone: string
          p_service_id: string
          p_slug: string
          p_starts_at: string
          p_teacher_id: string
        }
        Returns: string
      }
      submit_homework: {
        Args: { p_id: string; p_parent_note?: string }
        Returns: undefined
      }
      submit_platform_payment: {
        Args: {
          p_months: number
          p_note?: string
          p_plan: string
          p_source: string
        }
        Returns: string
      }
      submit_waitlist_entry: {
        Args: {
          p_child_birth_date: string
          p_child_name: string
          p_comment?: string
          p_parent_name: string
          p_parent_phone: string
          p_service_id: string
          p_slug: string
          p_teacher_id: string
          p_time_from: string
          p_time_to: string
          p_weekdays: number[]
        }
        Returns: undefined
      }
      subscription_current_freeze: {
        Args: { p_on_date?: string; p_subscription_id: string }
        Returns: unknown
      }
      subscription_discount_totals: {
        Args: { p_from: string; p_to: string }
        Returns: {
          discount_tiyin: number
          is_total: boolean
          reason_id: string
          reason_name: string
          sales: number
        }[]
      }
      subscription_discounts: {
        Args: { p_from: string; p_to: string }
        Returns: {
          archived: boolean
          discount_tiyin: number
          list_price_tiyin: number
          price_tiyin: number
          reason_id: string
          reason_name: string
          sold_by: string
          sold_by_name: string
          sold_by_role: string
          sold_on: string
          status: string
          student_id: string
          student_name: string
          subscription_id: string
          type_name: string
        }[]
      }
      subscription_freeze_days: {
        Args: { p_subscription_id: string }
        Returns: number
      }
      subscription_freeze_days_unchecked: {
        Args: { p_subscription_id: string }
        Returns: number
      }
      subscription_lessons_left: {
        Args: { p_subscription_id: string }
        Returns: number
      }
      subscription_overdue_unchecked: {
        Args: { p_center: string }
        Returns: {
          overdue_tiyin: number
          payer_id: string
          student_id: string
          subscription_id: string
        }[]
      }
      subscription_payment_summary: {
        Args: { p_subscription_id: string }
        Returns: {
          installments_total: number
          installments_unpaid: number
          next_due: string
          overdue_count: number
          paid_tiyin: number
          payment_state: string
          price_tiyin: number
        }[]
      }
      subscription_reminders: {
        Args: never
        Returns: {
          center_count: number
          skipped_count: number
        }[]
      }
      subscription_renewed: {
        Args: { p_subscription_id: string }
        Returns: boolean
      }
      subscription_state: {
        Args: { p_subscription_id: string }
        Returns: string
      }
      subscription_state_unchecked: {
        Args: { p_subscription_id: string }
        Returns: string
      }
      subscription_summary: {
        Args: { p_subscription_id: string }
        Returns: {
          allow_negative: boolean
          due_tiyin: number
          freeze_days: number
          freeze_from: string
          freeze_to: string
          lessons_left: number
          payout_tiyin: number
          refund_tiyin: number
          shortfall_tiyin: number
          state: string
          worked_tiyin: number
        }[]
      }
      subscription_type_breadth: { Args: { p_type: string }; Returns: number }
      subscription_type_covers: {
        Args: { p_service: string; p_type: string }
        Returns: boolean
      }
      subscription_visible_to_caller: {
        Args: { p_subscription_id: string }
        Returns: boolean
      }
      subscription_worked_unchecked: { Args: { p_id: string }; Returns: number }
      substitute_teacher: {
        Args: { p_lesson_id: string; p_new_teacher_id: string }
        Returns: undefined
      }
      suggest_speech_conclusion: {
        Args: { p_speech_areas: Json }
        Returns: string
      }
      switch_center: { Args: { p_center_id: string }; Returns: undefined }
      teacher_of_lesson: { Args: { p_lesson_id: string }; Returns: boolean }
      teacher_schedules_at: { Args: { p_now: string }; Returns: number }
      teacher_teaches_student: {
        Args: { p_student_id: string }
        Returns: boolean
      }
      teacher_vacation: {
        Args: { p_from: string; p_teacher_id: string; p_to: string }
        Returns: number
      }
      teacher_vacation_preview: {
        Args: { p_from: string; p_teacher_id: string; p_to: string }
        Returns: {
          as_substitute: boolean
          lesson_id: string
          starts_at: string
        }[]
      }
      telegram_user: { Args: { p_chat_id: number }; Returns: string }
      transfer_remaining: {
        Args: { p_from: string; p_to_student: string }
        Returns: string
      }
      uncover_lesson_debt: { Args: { p_cover_id: string }; Returns: undefined }
      unfreeze_subscription: {
        Args: { p_id: string; p_to?: string }
        Returns: undefined
      }
      unlink_telegram: { Args: never; Returns: boolean }
      update_diagnostic: {
        Args: {
          p_clinical_forms?: string[]
          p_conclusion?: string
          p_conclusion_code?: string
          p_date?: string
          p_id: string
          p_referrals?: Json
          p_sounds?: Json
          p_speech_areas?: Json
        }
        Returns: undefined
      }
      update_goal: {
        Args: {
          p_area?: string
          p_id: string
          p_sound?: string
          p_stage_id?: string
          p_target_date?: string
          p_title?: string
        }
        Returns: undefined
      }
      update_goal_progress: {
        Args: { p_id: string; p_note?: string; p_score?: number }
        Returns: undefined
      }
      update_homework: {
        Args: {
          p_due_on?: string
          p_exercise_ids?: string[]
          p_free_text?: string
          p_id: string
        }
        Returns: undefined
      }
      update_prosody_assessment: {
        Args: {
          p_breathing?: string
          p_conclusion?: string
          p_date?: string
          p_expected_updated_at?: string
          p_id: string
          p_intonation?: string
          p_logical_stress?: string
          p_rhythm?: string
          p_tempo?: string
          p_voice?: string
        }
        Returns: undefined
      }
      update_reading_writing_assessment: {
        Args: {
          p_conclusion?: string
          p_date?: string
          p_expected_updated_at?: string
          p_id: string
          p_reading_comprehension?: string
          p_reading_errors?: string[]
          p_reading_method?: string
          p_reading_pace?: string
          p_writing_errors?: string[]
          p_writing_quality?: string
        }
        Returns: undefined
      }
      update_syllable_assessment: {
        Args: {
          p_affected_classes?: string[]
          p_conclusion?: string
          p_date?: string
          p_error_types?: string[]
          p_expected_updated_at?: string
          p_id: string
        }
        Returns: undefined
      }
      upsert_message_template: {
        Args: {
          p_channel: string
          p_event_type: string
          p_is_active: boolean
          p_text: string
        }
        Returns: string
      }
      user_email: { Args: { p_user_id: string }; Returns: string }
      void_expense: {
        Args: { p_expense_id: string; p_reason: string }
        Returns: string
      }
      void_payment: {
        Args: { p_payment_id: string; p_reason: string }
        Returns: string
      }
      waitlist_digest_at: { Args: { p_now: string }; Returns: number }
      waitlist_entry_payer_match: {
        Args: { p_entry_id: string }
        Returns: {
          payer_id: string
          payer_name: string
        }[]
      }
      was_access_revoked: { Args: never; Returns: boolean }
      withdraw_platform_payment: {
        Args: { p_payment_id: string }
        Returns: undefined
      }
      withdraw_waitlist_entry: {
        Args: { p_entry_id: string; p_reason?: string }
        Returns: undefined
      }
      write_lesson_note: {
        Args: {
          p_lesson_id: string
          p_parent_summary?: string
          p_soap?: Json
          p_student_id: string
          p_teacher_id?: string
        }
        Returns: string
      }
      write_off_lesson_debt: {
        Args: {
          p_amount_tiyin: number
          p_expected_remaining_tiyin: number
          p_reason: string
          p_student_id: string
        }
        Returns: string
      }
      write_off_subscription: {
        Args: {
          p_expected_shortfall_tiyin: number
          p_id: string
          p_reason: string
        }
        Returns: string
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const

