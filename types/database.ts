export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  graphql_public: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      graphql: {
        Args: {
          extensions?: Json
          operationName?: string
          query?: string
          variables?: Json
        }
        Returns: Json
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      AdminAuditLog: {
        Row: {
          action: string
          actor_email: string | null
          actor_id: string | null
          actor_role: string | null
          changed_fields: string[] | null
          created_at: string
          id: number
          new_data: Json | null
          old_data: Json | null
          partner_id: string | null
          reason: string | null
          record_id: string
          table_name: string
        }
        ComputedFields: never
        Insert: {
          action: string
          actor_email?: string | null
          actor_id?: string | null
          actor_role?: string | null
          changed_fields?: string[] | null
          created_at?: string
          id?: number
          new_data?: Json | null
          old_data?: Json | null
          partner_id?: string | null
          reason?: string | null
          record_id: string
          table_name: string
        }
        Update: {
          action?: string
          actor_email?: string | null
          actor_id?: string | null
          actor_role?: string | null
          changed_fields?: string[] | null
          created_at?: string
          id?: number
          new_data?: Json | null
          old_data?: Json | null
          partner_id?: string | null
          reason?: string | null
          record_id?: string
          table_name?: string
        }
        Relationships: []
      }
      AdminUser: {
        Row: {
          created_at: string
          created_by: string | null
          role: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by?: string | null
          role: string
          user_id: string
        }
        Update: {
          created_at?: string
          created_by?: string | null
          role?: string
          user_id?: string
        }
        Relationships: []
      }
      app_config: {
        Row: {
          key: string
          updated_at: string
          value: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          key: string
          updated_at?: string
          value: NonNullable<Json>
        }
        Update: {
          key?: string
          updated_at?: string
          value?: NonNullable<Json>
        }
        Relationships: []
      }
      Author: {
        Row: {
          bio: Json | null
          created_at: string
          id: string
          image_url: string | null
          name: string
          sanity_id: string | null
          slug: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          bio?: Json | null
          created_at?: string
          id?: string
          image_url?: string | null
          name: string
          sanity_id?: string | null
          slug: string
          updated_at?: string
        }
        Update: {
          bio?: Json | null
          created_at?: string
          id?: string
          image_url?: string | null
          name?: string
          sanity_id?: string | null
          slug?: string
          updated_at?: string
        }
        Relationships: []
      }
      Bookmark: {
        Row: {
          created_at: string
          post_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          post_id?: string
          user_id?: string
        }
        Update: {
          created_at?: string
          post_id?: string
          user_id?: string
        }
        Relationships: []
      }
      Cafe: {
        Row: {
          address: string | null
          amenities: string[] | null
          chain_id: string
          created_at: string
          description: string | null
          email: string | null
          fts_vectors: unknown
          id: number
          image_url: string | null
          is_active: boolean | null
          latitude: number | null
          link: string | null
          location: unknown
          longitude: number | null
          loyalty_threshold_override: number | null
          name: string
          phone_number: string | null
          postcode: string | null
          rating: number | null
          reward_code: string | null
          show_details: boolean | null
          social_media: Json | null
          time_open: Json | null
        }
        ComputedFields: never
        Insert: {
          address?: string | null
          amenities?: string[] | null
          chain_id: string
          created_at?: string
          description?: string | null
          email?: string | null
          fts_vectors?: never
          id?: number
          image_url?: string | null
          is_active?: boolean | null
          latitude?: number | null
          link?: string | null
          location?: unknown
          longitude?: number | null
          loyalty_threshold_override?: number | null
          name: string
          phone_number?: string | null
          postcode?: string | null
          rating?: number | null
          reward_code?: string | null
          show_details?: boolean | null
          social_media?: Json | null
          time_open?: Json | null
        }
        Update: {
          address?: string | null
          amenities?: string[] | null
          chain_id?: string
          created_at?: string
          description?: string | null
          email?: string | null
          fts_vectors?: never
          id?: number
          image_url?: string | null
          is_active?: boolean | null
          latitude?: number | null
          link?: string | null
          location?: unknown
          longitude?: number | null
          loyalty_threshold_override?: number | null
          name?: string
          phone_number?: string | null
          postcode?: string | null
          rating?: number | null
          reward_code?: string | null
          show_details?: boolean | null
          social_media?: Json | null
          time_open?: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "Cafe_chain_id_fkey"
            columns: ["chain_id"]
            isOneToOne: false
            referencedRelation: "Chains"
            referencedColumns: ["id"]
          },
        ]
      }
      cafe_change_requests: {
        Row: {
          base_values: NonNullable<Json>
          cafe_id: number
          changes: NonNullable<Json>
          created_at: string
          decided_at: string | null
          id: string
          note: string | null
          partner_id: string
          reason: string | null
          resolutions: NonNullable<Json>
          reviewer_id: string | null
          status: string
          submitted_at: string | null
          submitted_by: string | null
          updated_at: string
          withdrawn_by: string | null
        }
        ComputedFields: never
        Insert: {
          base_values?: NonNullable<Json>
          cafe_id: number
          changes?: NonNullable<Json>
          created_at?: string
          decided_at?: string | null
          id?: string
          note?: string | null
          partner_id: string
          reason?: string | null
          resolutions?: NonNullable<Json>
          reviewer_id?: string | null
          status?: string
          submitted_at?: string | null
          submitted_by?: string | null
          updated_at?: string
          withdrawn_by?: string | null
        }
        Update: {
          base_values?: NonNullable<Json>
          cafe_id?: number
          changes?: NonNullable<Json>
          created_at?: string
          decided_at?: string | null
          id?: string
          note?: string | null
          partner_id?: string
          reason?: string | null
          resolutions?: NonNullable<Json>
          reviewer_id?: string | null
          status?: string
          submitted_at?: string | null
          submitted_by?: string | null
          updated_at?: string
          withdrawn_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "cafe_change_requests_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cafe_change_requests_partner_id_fkey"
            columns: ["partner_id"]
            isOneToOne: false
            referencedRelation: "partners"
            referencedColumns: ["id"]
          },
        ]
      }
      cafe_claim_notes: {
        Row: {
          author_id: string | null
          body: string
          claim_id: string
          created_at: string
          id: string
        }
        ComputedFields: never
        Insert: {
          author_id?: string | null
          body: string
          claim_id: string
          created_at?: string
          id?: string
        }
        Update: {
          author_id?: string | null
          body?: string
          claim_id?: string
          created_at?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "cafe_claim_notes_claim_id_fkey"
            columns: ["claim_id"]
            isOneToOne: false
            referencedRelation: "cafe_claims"
            referencedColumns: ["id"]
          },
        ]
      }
      cafe_claims: {
        Row: {
          cafe_id: number
          claimant_email: string
          claimant_name: string
          claimant_phone: string
          claimant_role: string
          contact_match: string
          created_at: string
          decided_at: string | null
          email_confirmed_at: string | null
          id: string
          ip_hash: string
          note: string | null
          reason: string | null
          reviewer_id: string | null
          source: string
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          claimant_email: string
          claimant_name: string
          claimant_phone: string
          claimant_role: string
          contact_match: string
          created_at?: string
          decided_at?: string | null
          email_confirmed_at?: string | null
          id?: string
          ip_hash: string
          note?: string | null
          reason?: string | null
          reviewer_id?: string | null
          source?: string
          status?: string
          updated_at?: string
        }
        Update: {
          cafe_id?: number
          claimant_email?: string
          claimant_name?: string
          claimant_phone?: string
          claimant_role?: string
          contact_match?: string
          created_at?: string
          decided_at?: string | null
          email_confirmed_at?: string | null
          id?: string
          ip_hash?: string
          note?: string | null
          reason?: string | null
          reviewer_id?: string | null
          source?: string
          status?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "cafe_claims_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      cafe_drink_prices: {
        Row: {
          cafe_id: number
          created_at: string
          drink_type_id: string
          id: string
          observed_at: string
          price_ngn: number
          source: string
          superseded_at: string | null
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          created_at?: string
          drink_type_id: string
          id?: string
          observed_at?: string
          price_ngn: number
          source: string
          superseded_at?: string | null
        }
        Update: {
          cafe_id?: number
          created_at?: string
          drink_type_id?: string
          id?: string
          observed_at?: string
          price_ngn?: number
          source?: string
          superseded_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "cafe_drink_prices_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "cafe_drink_prices_drink_type_id_fkey"
            columns: ["drink_type_id"]
            isOneToOne: false
            referencedRelation: "drink_types"
            referencedColumns: ["id"]
          },
        ]
      }
      CafeImages: {
        Row: {
          cafe_id: number
          created_at: string
          images_url: string[] | null
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          created_at?: string
          images_url?: string[] | null
        }
        Update: {
          cafe_id?: number
          created_at?: string
          images_url?: string[] | null
        }
        Relationships: [
          {
            foreignKeyName: "CafeImages_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: true
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      CafeMenu: {
        Row: {
          cafe_id: number
          created_at: string
          currency: string
          description: string | null
          id: string
          name: string
          price: number
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          created_at?: string
          currency: string
          description?: string | null
          id?: string
          name: string
          price: number
        }
        Update: {
          cafe_id?: number
          created_at?: string
          currency?: string
          description?: string | null
          id?: string
          name?: string
          price?: number
        }
        Relationships: [
          {
            foreignKeyName: "CafeMenu_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      Category: {
        Row: {
          created_at: string
          description: string | null
          id: string
          sanity_id: string | null
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          description?: string | null
          id?: string
          sanity_id?: string | null
          title: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          description?: string | null
          id?: string
          sanity_id?: string | null
          title?: string
          updated_at?: string
        }
        Relationships: []
      }
      Chains: {
        Row: {
          created_at: string
          id: string
          is_placeholder: boolean
          loyalty_threshold: number
          name: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          is_placeholder?: boolean
          loyalty_threshold?: number
          name: string
        }
        Update: {
          created_at?: string
          id?: string
          is_placeholder?: boolean
          loyalty_threshold?: number
          name?: string
        }
        Relationships: []
      }
      drink_types: {
        Row: {
          created_at: string
          id: string
          is_active: boolean
          name: string
          sort_order: number
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id: string
          is_active?: boolean
          name: string
          sort_order?: number
          updated_at?: string
        }
        Update: {
          created_at?: string
          id?: string
          is_active?: boolean
          name?: string
          sort_order?: number
          updated_at?: string
        }
        Relationships: []
      }
      Event: {
        Row: {
          address: string | null
          cafe_id: number | null
          created_at: string
          description: string | null
          end_time: string | null
          id: string
          image_url: string | null
          is_featured: boolean
          link: string | null
          published_at: string | null
          slug: string
          start_time: string
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          address?: string | null
          cafe_id?: number | null
          created_at?: string
          description?: string | null
          end_time?: string | null
          id?: string
          image_url?: string | null
          is_featured?: boolean
          link?: string | null
          published_at?: string | null
          slug: string
          start_time: string
          title: string
          updated_at?: string
        }
        Update: {
          address?: string | null
          cafe_id?: number | null
          created_at?: string
          description?: string | null
          end_time?: string | null
          id?: string
          image_url?: string | null
          is_featured?: boolean
          link?: string | null
          published_at?: string | null
          slug?: string
          start_time?: string
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "Event_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      guest_merge_claims: {
        Row: {
          created_at: string
          guest_user_id: string
          secret: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          guest_user_id: string
          secret?: string
        }
        Update: {
          created_at?: string
          guest_user_id?: string
          secret?: string
        }
        Relationships: []
      }
      OnboardingQuestion: {
        Row: {
          active: boolean
          created_at: string
          id: string
          multi_select: boolean
          options: string[]
          priority: number
          question: string
          sanity_id: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          active?: boolean
          created_at?: string
          id?: string
          multi_select?: boolean
          options?: string[]
          priority?: number
          question: string
          sanity_id?: string | null
          updated_at?: string
        }
        Update: {
          active?: boolean
          created_at?: string
          id?: string
          multi_select?: boolean
          options?: string[]
          priority?: number
          question?: string
          sanity_id?: string | null
          updated_at?: string
        }
        Relationships: []
      }
      partner_cafe_setup: {
        Row: {
          cafe_id: number
          counter_card_placed_at: string | null
          counter_card_placed_by: string | null
          created_at: string
          details_checked_at: string | null
          details_checked_by: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          counter_card_placed_at?: string | null
          counter_card_placed_by?: string | null
          created_at?: string
          details_checked_at?: string | null
          details_checked_by?: string | null
          updated_at?: string
        }
        Update: {
          cafe_id?: number
          counter_card_placed_at?: string | null
          counter_card_placed_by?: string | null
          created_at?: string
          details_checked_at?: string | null
          details_checked_by?: string | null
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "partner_cafe_setup_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: true
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      partner_invitations: {
        Row: {
          accepted_at: string | null
          accepted_by: string | null
          cafe_ids: number[]
          created_at: string
          email: string
          expires_at: string
          id: string
          invited_by: string | null
          partner_id: string
          role: string
          token_hash: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          accepted_at?: string | null
          accepted_by?: string | null
          cafe_ids?: number[]
          created_at?: string
          email: string
          expires_at?: string
          id?: string
          invited_by?: string | null
          partner_id: string
          role: string
          token_hash: string
          updated_at?: string
        }
        Update: {
          accepted_at?: string | null
          accepted_by?: string | null
          cafe_ids?: number[]
          created_at?: string
          email?: string
          expires_at?: string
          id?: string
          invited_by?: string | null
          partner_id?: string
          role?: string
          token_hash?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "partner_invitations_partner_id_fkey"
            columns: ["partner_id"]
            isOneToOne: false
            referencedRelation: "partners"
            referencedColumns: ["id"]
          },
        ]
      }
      partner_member_cafes: {
        Row: {
          cafe_id: number
          created_at: string
          member_id: string
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          created_at?: string
          member_id: string
        }
        Update: {
          cafe_id?: number
          created_at?: string
          member_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "partner_member_cafes_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "partner_member_cafes_member_id_fkey"
            columns: ["member_id"]
            isOneToOne: false
            referencedRelation: "partner_members"
            referencedColumns: ["id"]
          },
        ]
      }
      partner_members: {
        Row: {
          created_at: string
          email_review_decisions: boolean
          email_team_updates: boolean
          id: string
          partner_id: string
          role: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email_review_decisions?: boolean
          email_team_updates?: boolean
          id?: string
          partner_id: string
          role: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          email_review_decisions?: boolean
          email_team_updates?: boolean
          id?: string
          partner_id?: string
          role?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "partner_members_partner_id_fkey"
            columns: ["partner_id"]
            isOneToOne: false
            referencedRelation: "partners"
            referencedColumns: ["id"]
          },
        ]
      }
      partners: {
        Row: {
          chain_id: string
          created_at: string
          display_name: string
          features: NonNullable<Json>
          founding_partner: boolean
          id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          chain_id: string
          created_at?: string
          display_name: string
          features?: NonNullable<Json>
          founding_partner?: boolean
          id?: string
          updated_at?: string
        }
        Update: {
          chain_id?: string
          created_at?: string
          display_name?: string
          features?: NonNullable<Json>
          founding_partner?: boolean
          id?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "partners_chain_id_fkey"
            columns: ["chain_id"]
            isOneToOne: true
            referencedRelation: "Chains"
            referencedColumns: ["id"]
          },
        ]
      }
      Post: {
        Row: {
          author_id: string | null
          body: string | null
          created_at: string
          id: string
          main_image_url: string | null
          published_at: string | null
          sanity_id: string | null
          slug: string
          summary: string | null
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          author_id?: string | null
          body?: string | null
          created_at?: string
          id?: string
          main_image_url?: string | null
          published_at?: string | null
          sanity_id?: string | null
          slug: string
          summary?: string | null
          title: string
          updated_at?: string
        }
        Update: {
          author_id?: string | null
          body?: string | null
          created_at?: string
          id?: string
          main_image_url?: string | null
          published_at?: string | null
          sanity_id?: string | null
          slug?: string
          summary?: string | null
          title?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "Post_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "Author"
            referencedColumns: ["id"]
          },
        ]
      }
      PostCategory: {
        Row: {
          category_id: string
          created_at: string
          post_id: string
        }
        ComputedFields: never
        Insert: {
          category_id: string
          created_at?: string
          post_id: string
        }
        Update: {
          category_id?: string
          created_at?: string
          post_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "PostCategory_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "Category"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "PostCategory_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "Post"
            referencedColumns: ["id"]
          },
        ]
      }
      Profile: {
        Row: {
          created_at: string
          id: string
          onboarding_completed: boolean
          onboarding_responses: Json | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id: string
          onboarding_completed?: boolean
          onboarding_responses?: Json | null
        }
        Update: {
          created_at?: string
          id?: string
          onboarding_completed?: boolean
          onboarding_responses?: Json | null
        }
        Relationships: []
      }
      push_tokens: {
        Row: {
          app_version: string
          created_at: string
          id: string
          platform: string
          token: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          app_version: string
          created_at?: string
          id?: string
          platform: string
          token: string
          updated_at?: string
          user_id: string
        }
        Update: {
          app_version?: string
          created_at?: string
          id?: string
          platform?: string
          token?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      Recipe: {
        Row: {
          cook_time_minutes: number | null
          created_at: string
          description: string | null
          difficulty: string | null
          id: string
          image_url: string | null
          ingredients: NonNullable<Json>
          instructions: NonNullable<Json>
          prep_time_minutes: number | null
          published_at: string | null
          servings: number | null
          slug: string
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          cook_time_minutes?: number | null
          created_at?: string
          description?: string | null
          difficulty?: string | null
          id?: string
          image_url?: string | null
          ingredients?: NonNullable<Json>
          instructions?: NonNullable<Json>
          prep_time_minutes?: number | null
          published_at?: string | null
          servings?: number | null
          slug: string
          title: string
          updated_at?: string
        }
        Update: {
          cook_time_minutes?: number | null
          created_at?: string
          description?: string | null
          difficulty?: string | null
          id?: string
          image_url?: string | null
          ingredients?: NonNullable<Json>
          instructions?: NonNullable<Json>
          prep_time_minutes?: number | null
          published_at?: string | null
          servings?: number | null
          slug?: string
          title?: string
          updated_at?: string
        }
        Relationships: []
      }
      Rewards: {
        Row: {
          chain_id: string
          earned_store: number
          id: string
          issued_at: string
          redeemed_at: string | null
          redeemed_store: number | null
          status: string
          user_id: string
          voided_at: string | null
        }
        ComputedFields: never
        Insert: {
          chain_id: string
          earned_store: number
          id?: string
          issued_at?: string
          redeemed_at?: string | null
          redeemed_store?: number | null
          status?: string
          user_id: string
          voided_at?: string | null
        }
        Update: {
          chain_id?: string
          earned_store?: number
          id?: string
          issued_at?: string
          redeemed_at?: string | null
          redeemed_store?: number | null
          status?: string
          user_id?: string
          voided_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "Rewards_chain_id_fkey"
            columns: ["chain_id"]
            isOneToOne: false
            referencedRelation: "Chains"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "Rewards_earned_store_fkey"
            columns: ["earned_store"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "Rewards_redeemed_store_fkey"
            columns: ["redeemed_store"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      RewardTransaction: {
        Row: {
          created_at: string
          id: string
          store_id: number
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          store_id: number
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          store_id?: number
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "RewardTransaction_store_id_fkey"
            columns: ["store_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      SavedCafe: {
        Row: {
          cafe_id: number
          created_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          cafe_id: number
          created_at?: string
          user_id?: string
        }
        Update: {
          cafe_id?: number
          created_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "SavedCafe_cafe_id_fkey"
            columns: ["cafe_id"]
            isOneToOne: false
            referencedRelation: "Cafe"
            referencedColumns: ["id"]
          },
        ]
      }
      UserChainLoyalty: {
        Row: {
          chain_id: string
          created_at: string
          id: string
          last_reset_at: string
          punch_count: number | null
          reward_count: number | null
          updated_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          chain_id: string
          created_at?: string
          id?: string
          last_reset_at?: string
          punch_count?: number | null
          reward_count?: number | null
          updated_at?: string | null
          user_id: string
        }
        Update: {
          chain_id?: string
          created_at?: string
          id?: string
          last_reset_at?: string
          punch_count?: number | null
          reward_count?: number | null
          updated_at?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "UserChainLoyalty_chain_id_fkey"
            columns: ["chain_id"]
            isOneToOne: false
            referencedRelation: "Chains"
            referencedColumns: ["id"]
          },
        ]
      }
      Waitlist: {
        Row: {
          created_at: string
          email: string
          id: number
          resend_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          id?: number
          resend_id: string
        }
        Update: {
          created_at?: string
          email?: string
          id?: number
          resend_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      accept_partner_invitation: { Args: { p_token: string }; Returns: string }
      add_reward_stamp: {
        Args: { p_cafe_code: string; p_user_id: string }
        Returns: string
      }
      admin_adjust_punch_count: {
        Args: {
          p_chain_id: string
          p_new_count: number
          p_reason: string
          p_user_id: string
        }
        Returns: {
          chain_id: string
          created_at: string
          id: string
          last_reset_at: string
          punch_count: number | null
          reward_count: number | null
          updated_at: string | null
          user_id: string
        }
        SetofOptions: {
          from: "*"
          to: "UserChainLoyalty"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      admin_reset_onboarding: {
        Args: { p_reason: string; p_user_id: string }
        Returns: undefined
      }
      admin_void_reward: {
        Args: { p_reason: string; p_reward_id: string }
        Returns: {
          chain_id: string
          earned_store: number
          id: string
          issued_at: string
          redeemed_at: string | null
          redeemed_store: number | null
          status: string
          user_id: string
          voided_at: string | null
        }
        SetofOptions: {
          from: "*"
          to: "Rewards"
          isOneToOne: true
          isSetofReturn: false
        }
      }
      approve_cafe_change: {
        Args: {
          p_photos?: string[]
          p_request_id: string
          p_resolutions?: Json
        }
        Returns: undefined
      }
      approve_cafe_claim: {
        Args: {
          p_claim_id: string
          p_confirmed_by_call?: boolean
          p_speaks_for_chain?: boolean
          p_token_hash: string
        }
        Returns: string
      }
      can_access_cafe: { Args: { p_cafe_id: number }; Returns: boolean }
      can_access_staged_photo: { Args: { p_name: string }; Returns: boolean }
      can_delete_staged_photo: { Args: { p_name: string }; Returns: boolean }
      confirm_cafe_claim_email: {
        Args: { p_claim_id: string }
        Returns: boolean
      }
      create_guest_merge_claim: {
        Args: Record<PropertyKey, never>
        Returns: string
      }
      get_closest_cafes: {
        Args: {
          amenity_ids?: string[]
          has_reward?: boolean
          max_results?: number
          search_term?: string
          user_lat: number
          user_long: number
        }
        Returns: {
          address: string
          amenities: string[]
          description: string
          distance_meters: number
          email: string
          id: number
          image_url: string
          images_url: string[]
          latitude: number
          link: string
          longitude: number
          name: string
          phone_number: string
          rating: number
          reward_code: string
          show_details: boolean
          social_media: Json
          time_open: Json
        }[]
      }
      is_admin: { Args: Record<PropertyKey, never>; Returns: boolean }
      is_partner_member: { Args: { p_partner_id: string }; Returns: boolean }
      is_partner_owner: { Args: { p_partner_id: string }; Returns: boolean }
      is_staff: { Args: Record<PropertyKey, never>; Returns: boolean }
      log_staff_login: { Args: { p_method: string }; Returns: undefined }
      merge_guest_data: {
        Args: { merge_secret: string; old_user_id: string }
        Returns: Json
      }
      my_cafe_claims: {
        Args: Record<PropertyKey, never>
        Returns: {
          cafe_id: number
          cafe_name: string
          contact_match: string
          created_at: string
          decided_at: string
          email_confirmed_at: string
          id: string
          reason: string
          status: string
        }[]
      }
      partner_cafe_saves: {
        Args: { p_partner_id: string }
        Returns: {
          cafe_id: number
          saves: number
        }[]
      }
      partner_first_redemptions: {
        Args: { p_partner_id: string }
        Returns: {
          cafe_id: number
          first_redeemed_at: string
        }[]
      }
      partner_people: {
        Args: { p_partner_id: string }
        Returns: {
          email: string
          is_member: boolean
          name: string
          user_id: string
        }[]
      }
      partner_reward_summary: {
        Args: {
          p_cafe_id?: number
          p_from: string
          p_partner_id: string
          p_to: string
        }
        Returns: Json
      }
      redeem_reward: {
        Args: { p_cafe_code: string; p_reward_id: string }
        Returns: string
      }
      reject_cafe_change: {
        Args: { p_reason: string; p_request_id: string }
        Returns: undefined
      }
      reject_cafe_claim: {
        Args: { p_claim_id: string; p_reason: string }
        Returns: undefined
      }
      set_partner_emails: {
        Args: {
          p_partner_id: string
          p_review_decisions?: boolean
          p_team_updates?: boolean
        }
        Returns: undefined
      }
      set_partner_feature: {
        Args: {
          p_feature: string
          p_on: boolean
          p_partner_id: string
          p_reason: string
        }
        Returns: undefined
      }
      staff_role: { Args: Record<PropertyKey, never>; Returns: string }
      submit_cafe_change: {
        Args: { p_request_id: string; p_seen?: Json }
        Returns: undefined
      }
      submit_cafe_claim: {
        Args: {
          p_cafe_id: number
          p_email: string
          p_ip_hash: string
          p_name: string
          p_note?: string
          p_phone: string
          p_role: string
          p_source?: string
        }
        Returns: Json
      }
      withdraw_cafe_change: {
        Args: { p_request_id: string }
        Returns: undefined
      }
      withdraw_cafe_claim: { Args: { p_claim_id: string }; Returns: undefined }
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
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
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
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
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
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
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
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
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
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  graphql_public: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const
