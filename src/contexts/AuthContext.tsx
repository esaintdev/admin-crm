import React, { createContext, useContext, useEffect, useState } from 'react'
import { User as AuthUser } from '@supabase/supabase-js'
import { supabase, Admin } from '../lib/supabase'
import toast from 'react-hot-toast'

interface AuthContextType {
  user: AuthUser | null
  admin: Admin | null
  loading: boolean
  signIn: (email: string, password: string) => Promise<void>
  signOut: () => Promise<void>
  signUp: (email: string, password: string, name: string) => Promise<void>
}

const AuthContext = createContext<AuthContextType | undefined>(undefined)

export const useAuth = () => {
  const context = useContext(AuthContext)
  if (context === undefined) {
    throw new Error('useAuth must be used within an AuthProvider')
  }
  return context
}

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<AuthUser | null>(null)
  const [admin, setAdmin] = useState<Admin | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    // Get initial session
    supabase.auth.getSession().then(({ data: { session } }) => {
      setUser(session?.user ?? null)
      if (session?.user) {
        fetchAdminProfile(session.user.id)
      } else {
        setLoading(false)
      }
    })

    // Listen for auth changes
    const { data: { subscription } } = supabase.auth.onAuthStateChange(async (event, session) => {
      setUser(session?.user ?? null)
      if (session?.user) {
        if (event === 'SIGNED_IN') {
          await ensureAdminProfile(session.user)
        }
        await fetchAdminProfile(session.user.id)
      } else {
        setAdmin(null)
        setLoading(false)
      }
    })

    return () => subscription.unsubscribe()
  }, [])

  const ensureAdminProfile = async (authUser: AuthUser) => {
    try {
      // Check if admin profile already exists
      const { data: existingAdmin } = await supabase
        .from('admins')
        .select('*')
        .eq('auth_user_id', authUser.id)
        .single()

      if (!existingAdmin) {
        // Create admin profile if email contains 'admin'
        const email = authUser.email || ''
        if (email.toLowerCase().includes('admin')) {
          const { error } = await supabase
            .from('admins')
            .insert([{
              auth_user_id: authUser.id,
              email: authUser.email,
              name: authUser.user_metadata?.name || email.split('@')[0],
              role: 'admin',
              is_active: true
            }])

          if (error) {
            console.error('Error creating admin profile:', error)
          } else {
            toast.success('Admin profile created successfully!')
          }
        }
      }
    } catch (error) {
      console.error('Error ensuring admin profile:', error)
    }
  }

  const fetchAdminProfile = async (userId: string) => {
    try {
      const { data, error } = await supabase
        .from('admins')
        .select('*')
        .eq('auth_user_id', userId)
        .eq('is_active', true)
        .single()

      if (error) {
        console.error('Error fetching admin profile:', error)
        setAdmin(null)
      } else {
        setAdmin(data)
      }
    } catch (error) {
      console.error('Error fetching admin profile:', error)
      setAdmin(null)
    } finally {
      setLoading(false)
    }
  }

  const signIn = async (email: string, password: string) => {
    const { error } = await supabase.auth.signInWithPassword({
      email,
      password,
    })

    if (error) {
      throw error
    }

    toast.success('Successfully signed in!')
  }

  const signOut = async () => {
    const { error } = await supabase.auth.signOut()
    if (error) {
      throw error
    }
    toast.success('Successfully signed out!')
  }

  const signUp = async (email: string, password: string, name: string) => {
    const { error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: {
          name: name,
        },
        emailRedirectTo: `${window.location.origin}/`,
      },
    })

    if (error) {
      throw error
    }

    toast.success('Admin account created! Please check your email to confirm your account.')
  }

  const value = {
    user,
    admin,
    loading,
    signIn,
    signOut,
    signUp,
  }

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}
