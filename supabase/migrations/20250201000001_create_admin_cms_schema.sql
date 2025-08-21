/*
# Admin CMS Database Schema Setup
Complete database structure for user management system with admin authentication

## Query Description: 
This migration creates the complete database structure for an admin CMS system. It includes user management tables, admin authentication, activity logging, and proper security policies. This is a foundational setup that enables secure user data management with role-based access control.

## Metadata:
- Schema-Category: "Structural"
- Impact-Level: "Medium" 
- Requires-Backup: false
- Reversible: true

## Structure Details:
- users table: Core user data storage
- admins table: Admin user management with roles
- activity_logs table: Track all user management activities
- RLS policies for security
- Indexes for performance

## Security Implications:
- RLS Status: Enabled
- Policy Changes: Yes
- Auth Requirements: Admin authentication required for all operations

## Performance Impact:
- Indexes: Added for email, phone, created_at, admin_id
- Triggers: Added for updated_at timestamps
- Estimated Impact: Minimal, optimized for quick searches and filtering
*/

-- Enable necessary extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Create custom types
CREATE TYPE admin_role AS ENUM ('super_admin', 'manager', 'admin');
CREATE TYPE activity_type AS ENUM ('create', 'update', 'delete', 'email', 'sms', 'login');

-- Create users table for managing customer/user data
CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    email VARCHAR(255) UNIQUE NOT NULL,
    phone VARCHAR(20),
    notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create admins table for admin authentication and role management
CREATE TABLE IF NOT EXISTS admins (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    auth_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    email VARCHAR(255) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    role admin_role DEFAULT 'admin',
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create activity_logs table for tracking all admin actions
CREATE TABLE IF NOT EXISTS activity_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    admin_id UUID REFERENCES admins(id) ON DELETE SET NULL,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    activity_type activity_type NOT NULL,
    description TEXT,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
CREATE INDEX IF NOT EXISTS idx_users_phone ON users(phone);
CREATE INDEX IF NOT EXISTS idx_users_created_at ON users(created_at);
CREATE INDEX IF NOT EXISTS idx_admins_auth_user_id ON admins(auth_user_id);
CREATE INDEX IF NOT EXISTS idx_admins_email ON admins(email);
CREATE INDEX IF NOT EXISTS idx_activity_logs_admin_id ON activity_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_user_id ON activity_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_created_at ON activity_logs(created_at);

-- Create updated_at trigger function
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Create triggers for updated_at
CREATE TRIGGER update_users_updated_at 
    BEFORE UPDATE ON users 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_admins_updated_at 
    BEFORE UPDATE ON admins 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column();

-- Enable Row Level Security
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE activity_logs ENABLE ROW LEVEL SECURITY;

-- Create RLS policies for users table
CREATE POLICY "Admins can view all users" ON users
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

CREATE POLICY "Admins can create users" ON users
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

CREATE POLICY "Admins can update users" ON users
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

CREATE POLICY "Super admins and managers can delete users" ON users
    FOR DELETE USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true 
            AND role IN ('super_admin', 'manager')
        )
    );

-- Create RLS policies for admins table
CREATE POLICY "Admins can view all admins" ON admins
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

CREATE POLICY "Super admins can manage admins" ON admins
    FOR ALL USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true 
            AND role = 'super_admin'
        )
    );

-- Create RLS policies for activity_logs table
CREATE POLICY "Admins can view activity logs" ON activity_logs
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

CREATE POLICY "Admins can create activity logs" ON activity_logs
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE auth_user_id = auth.uid() 
            AND is_active = true
        )
    );

-- Insert sample super admin (you'll need to create this user in Supabase Auth first)
-- Note: Replace 'your-auth-user-id' with actual auth user ID after creating admin user
-- INSERT INTO admins (auth_user_id, email, name, role) 
-- VALUES ('your-auth-user-id', 'admin@example.com', 'Super Admin', 'super_admin');

-- Create function to automatically create admin profile when auth user is created
CREATE OR REPLACE FUNCTION public.handle_new_admin_user() 
RETURNS TRIGGER AS $$
BEGIN
    -- Only create admin profile if the email contains 'admin' or is specifically added
    IF NEW.email LIKE '%admin%' THEN
        INSERT INTO public.admins (auth_user_id, email, name, role)
        VALUES (NEW.id, NEW.email, COALESCE(NEW.raw_user_meta_data->>'name', 'Admin User'), 'admin');
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger for new admin users
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_admin_user();
