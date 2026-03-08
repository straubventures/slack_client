class RepoPolicy < ApplicationRecord
  validates :repo_name, presence: true, uniqueness: true
  validates :github_org, presence: true

  scope :active, -> { where(active: true) }

  def self.for_repo(repo_name)
    active.find_by(repo_name: repo_name)
  end
end
