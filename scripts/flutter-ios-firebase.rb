# Adds GoogleService-Info.plist to the Flutter iOS project (the file comes from a GitHub secret at build time).
require 'xcodeproj'
proj = Xcodeproj::Project.open('flutter_app/ios/Runner.xcodeproj')
target = proj.targets.find { |t| t.name == 'Runner' }
group = proj.main_group.find_subpath('Runner', false)
unless group.files.any? { |f| f.path == 'GoogleService-Info.plist' }
  ref = group.new_reference('GoogleService-Info.plist')
  target.resources_build_phase.add_file_reference(ref, true)
  proj.save
  puts 'Added GoogleService-Info.plist to the Runner target'
end
