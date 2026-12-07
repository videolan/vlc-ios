#!/usr/bin/ruby

class VLC
  def self.info_plist_path
    {
      iOS: '../Sources/VLC for iOS-Info.plist',
      tvOS: '../Apple-TV/Info.plist'
    }
  end

  def self.app_store_screenshots
    %w[01_video_list 05_audio_artists 10_audio_tracks 25_video_player_hud]
  end

  def self.app_store_screenshot_sizes
    {
      'APP_IPHONE_DUO' => [[1398, 2034], [2034, 1398]]
    }
  end

  def self.app_store_locales
    {
      'nb' => 'no'
    }
  end
end
