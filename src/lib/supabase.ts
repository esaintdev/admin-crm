import { createClient } from '@supabase/supabase-js'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

export const supabase = createClient(supabaseUrl, supabaseAnonKey)

// Types
export interface User {
  id: string
  name: string
  email: string
  phone?: string
  notes?: string
  created_at: string
  updated_at: string
}

export interface Admin {
  id: string
  auth_user_id: string
  email: string
  name: string
  role: 'super_admin' | 'manager' | 'admin'
  is_active: boolean
  created_at: string
  updated_at: string
}

export interface ActivityLog {
  id: string
  admin_id: string
  user_id?: string
  activity_type: 'create' | 'update' | 'delete' | 'email' | 'sms' | 'login'
  description: string
  metadata: Record<string, any>
  created_at: string
  admins?: Admin
  users?: User
}
