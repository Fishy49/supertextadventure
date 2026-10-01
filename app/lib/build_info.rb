# frozen_string_literal: true

# What build is this? Read once at first use: the GIT_SHA environment variable
# when the deploy sets it, else the checked-out commit, else "local".
module BuildInfo
  module_function

  def sha
    @sha ||= ENV["GIT_SHA"].presence&.first(7) || sha_from_git || "local"
  end

  def sha_from_git
    git_dir = Rails.root.join(".git")
    head = git_dir.join("HEAD").read.strip
    ref = head.delete_prefix("ref: ")
    sha = ref == head ? head : git_dir.join(ref).read.strip
    sha.first(7)
  rescue SystemCallError
    nil
  end
end
