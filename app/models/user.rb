class User < ApplicationRecord
  has_many :owned_workspaces, class_name: "Workspace", foreign_key: :owner_id, inverse_of: :owner,
                              dependent: :restrict_with_exception
  has_many :workspace_memberships, dependent: :destroy
  has_many :workspaces, through: :workspace_memberships
  has_many :chatbot_versions, dependent: :restrict_with_exception
  has_many :audit_logs, dependent: :nullify

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable, :confirmable,
         :recoverable, :rememberable, :validatable

  def display_name
    [first_name, last_name].compact_blank.join(" ").presence || email
  end

  def membership_for(workspace)
    workspace_memberships.find_by(workspace: workspace)
  end

  def member_of?(workspace)
    membership_for(workspace).present? || platform_admin?
  end
end
