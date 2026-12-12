#Requires -Version 5.1
<#
    KATSO - my helpdesk toolkit, it only works inside the networks you allow in Settings
    Built for Windows 10 22H2 and up, runs local with whoever's logged in
    Start it from Katso.cmd, I did it that way because the window needs an STA PowerShell
#>
param(
    # I pass this in when Katso relaunches itself through runas /netonly, it's only used for the status bar
    [string]$NetUser
)

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
$ErrorActionPreference = 'Continue'
$AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $AppDir 'Katso.Core.psm1') -Force -DisableNameChecking

#region ------------------------------------------------------------ Windows 95 look

$Styles = @'


<Style TargetType="TextBlock">
  <Setter Property="VerticalAlignment" Value="Center"/>
</Style>

<Style TargetType="Button">
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="Background" Value="{DynamicResource K_Face}"/>
  <Setter Property="Padding" Value="10,3"/>
  <Setter Property="MinHeight" Value="23"/>
  <Setter Property="MinWidth" Value="75"/>
  <Setter Property="Margin" Value="0,0,5,0"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Grid Background="{TemplateBinding Background}">
          <Border x:Name="o1" BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
          <Border x:Name="o2" BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
          <Border x:Name="i1" Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="1,1,0,0"/>
          <Border x:Name="i2" Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
          <Rectangle x:Name="fv" Margin="4,3" Stroke="{DynamicResource K_Text}" StrokeThickness="1" StrokeDashArray="1 1" Visibility="Collapsed"/>
          <ContentPresenter x:Name="cp" Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center" RecognizesAccessKey="True"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsKeyboardFocused" Value="True">
            <Setter TargetName="fv" Property="Visibility" Value="Visible"/>
          </Trigger>
          <Trigger Property="IsPressed" Value="True">
            <Setter TargetName="o1" Property="BorderBrush" Value="{DynamicResource K_Dk}"/>
            <Setter TargetName="o2" Property="BorderBrush" Value="{DynamicResource K_Hi}"/>
            <Setter TargetName="i1" Property="BorderBrush" Value="{DynamicResource K_Sh}"/>
            <Setter TargetName="i2" Property="BorderBrush" Value="{DynamicResource K_Mid}"/>
            <Setter TargetName="cp" Property="RenderTransform">
              <Setter.Value><TranslateTransform X="1" Y="1"/></Setter.Value>
            </Setter>
          </Trigger>
          <Trigger Property="IsEnabled" Value="False">
            <Setter Property="Foreground" Value="{DynamicResource K_Sh}"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style x:Key="CapBtn" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="MinWidth" Value="16"/>
  <Setter Property="Width" Value="16"/>
  <Setter Property="MinHeight" Value="14"/>
  <Setter Property="Height" Value="14"/>
  <Setter Property="Padding" Value="0"/>
  <Setter Property="Margin" Value="0"/>
  <Setter Property="Focusable" Value="False"/>
</Style>

<Style x:Key="ScrollArrow" TargetType="RepeatButton">
  <Setter Property="Focusable" Value="False"/>
  <Setter Property="IsTabStop" Value="False"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="RepeatButton">
        <Grid Background="{DynamicResource K_Face}">
          <Border x:Name="o1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="1,1,0,0"/>
          <Border x:Name="o2" BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
          <Border x:Name="i1" Margin="1" BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
          <Border x:Name="i2" Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
          <ContentPresenter x:Name="cp" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsPressed" Value="True">
            <Setter TargetName="o1" Property="BorderBrush" Value="{DynamicResource K_Sh}"/>
            <Setter TargetName="o2" Property="BorderBrush" Value="{DynamicResource K_Sh}"/>
            <Setter TargetName="i1" Property="BorderBrush" Value="{DynamicResource K_Face}"/>
            <Setter TargetName="i2" Property="BorderBrush" Value="{DynamicResource K_Face}"/>
            <Setter TargetName="cp" Property="RenderTransform">
              <Setter.Value><TranslateTransform X="1" Y="1"/></Setter.Value>
            </Setter>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style x:Key="ScrollPage" TargetType="RepeatButton">
  <Setter Property="Focusable" Value="False"/>
  <Setter Property="IsTabStop" Value="False"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="Thumb">
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Thumb">
        <Grid Background="{DynamicResource K_Face}">
          <Border BorderBrush="{DynamicResource K_Mid}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<ControlTemplate x:Key="VScroll" TargetType="ScrollBar">
  <Grid Background="{DynamicResource Dither}">
    <Grid.RowDefinitions><RowDefinition Height="16"/><RowDefinition Height="*"/><RowDefinition Height="16"/></Grid.RowDefinitions>
    <RepeatButton Grid.Row="0" Style="{StaticResource ScrollArrow}" Command="ScrollBar.LineUpCommand"><Path Data="M0,4 L7,4 L3.5,0.5 Z" Fill="{DynamicResource K_Text}"/></RepeatButton>
    <Track x:Name="PART_Track" Grid.Row="1" IsDirectionReversed="True">
      <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource ScrollPage}" Command="ScrollBar.PageUpCommand"/></Track.DecreaseRepeatButton>
      <Track.Thumb><Thumb MinHeight="12"/></Track.Thumb>
      <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource ScrollPage}" Command="ScrollBar.PageDownCommand"/></Track.IncreaseRepeatButton>
    </Track>
    <RepeatButton Grid.Row="2" Style="{StaticResource ScrollArrow}" Command="ScrollBar.LineDownCommand"><Path Data="M0,0.5 L7,0.5 L3.5,4 Z" Fill="{DynamicResource K_Text}"/></RepeatButton>
  </Grid>
</ControlTemplate>

<ControlTemplate x:Key="HScroll" TargetType="ScrollBar">
  <Grid Background="{DynamicResource Dither}">
    <Grid.ColumnDefinitions><ColumnDefinition Width="16"/><ColumnDefinition Width="*"/><ColumnDefinition Width="16"/></Grid.ColumnDefinitions>
    <RepeatButton Grid.Column="0" Style="{StaticResource ScrollArrow}" Command="ScrollBar.LineLeftCommand"><Path Data="M4,0 L4,7 L0.5,3.5 Z" Fill="{DynamicResource K_Text}"/></RepeatButton>
    <Track x:Name="PART_Track" Grid.Column="1">
      <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource ScrollPage}" Command="ScrollBar.PageLeftCommand"/></Track.DecreaseRepeatButton>
      <Track.Thumb><Thumb MinWidth="12"/></Track.Thumb>
      <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource ScrollPage}" Command="ScrollBar.PageRightCommand"/></Track.IncreaseRepeatButton>
    </Track>
    <RepeatButton Grid.Column="2" Style="{StaticResource ScrollArrow}" Command="ScrollBar.LineRightCommand"><Path Data="M0.5,0 L0.5,7 L4,3.5 Z" Fill="{DynamicResource K_Text}"/></RepeatButton>
  </Grid>
</ControlTemplate>

<Style TargetType="ScrollBar">
  <Setter Property="Width" Value="16"/>
  <Setter Property="MinWidth" Value="16"/>
  <Setter Property="Template" Value="{StaticResource VScroll}"/>
  <Style.Triggers>
    <Trigger Property="Orientation" Value="Horizontal">
      <Setter Property="Width" Value="Auto"/>
      <Setter Property="MinWidth" Value="0"/>
      <Setter Property="Height" Value="16"/>
      <Setter Property="MinHeight" Value="16"/>
      <Setter Property="Template" Value="{StaticResource HScroll}"/>
    </Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Sunken" TargetType="ContentControl">
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ContentControl">
        <Grid>
          <Border BorderBrush="{DynamicResource K_Sh}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="0,0,1,1"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Dk}" BorderThickness="1,1,0,0"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="0,0,1,1"/>
          <ContentPresenter Margin="2"/>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style x:Key="StatusCell" TargetType="ContentControl">
  <Setter Property="Margin" Value="0,0,2,0"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ContentControl">
        <Grid>
          <Border BorderBrush="{DynamicResource K_Sh}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="0,0,1,1"/>
          <ContentPresenter Margin="4,2"/>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="TextBox">
  <Setter Property="Background" Value="{DynamicResource K_Field}"/>
  <Setter Property="Padding" Value="2,1"/>
  <Setter Property="MinHeight" Value="21"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="SelectionBrush" Value="{DynamicResource K_Accent}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TextBox">
        <Grid>
          <Border BorderBrush="{DynamicResource K_Sh}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="0,0,1,1"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Dk}" BorderThickness="1,1,0,0"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="0,0,1,1"/>
          <Border Margin="2" Background="{TemplateBinding Background}">
            <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"/>
          </Border>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="PasswordBox">
  <Setter Property="Background" Value="{DynamicResource K_Field}"/>
  <Setter Property="Padding" Value="2,1"/>
  <Setter Property="MinHeight" Value="21"/>
  <Setter Property="SelectionBrush" Value="{DynamicResource K_Accent}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="PasswordBox">
        <Grid>
          <Border BorderBrush="{DynamicResource K_Sh}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="0,0,1,1"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Dk}" BorderThickness="1,1,0,0"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="0,0,1,1"/>
          <Border Margin="2" Background="{TemplateBinding Background}">
            <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
          </Border>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="CheckBox">
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="CheckBox">
        <StackPanel Orientation="Horizontal" Background="Transparent">
          <Grid Width="13" Height="13" Background="{DynamicResource K_Field}">
            <Border BorderBrush="{DynamicResource K_Sh}" BorderThickness="1,1,0,0"/>
            <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="0,0,1,1"/>
            <Border Margin="1" BorderBrush="{DynamicResource K_Dk}" BorderThickness="1,1,0,0"/>
            <Border Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="0,0,1,1"/>
            <Path x:Name="chk" Data="M3,5 L5,7 L10,2 L10,4 L5,9 L3,7 Z" Fill="{DynamicResource K_Text}" Visibility="Collapsed"/>
          </Grid>
          <ContentPresenter Margin="5,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="chk" Property="Visibility" Value="Visible"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="GroupBox">
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="Margin" Value="0,0,0,6"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="GroupBox">
        <Grid>
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Border Grid.RowSpan="2" Margin="1,8,0,0" BorderBrush="{DynamicResource K_Hi}" BorderThickness="1"/>
          <Border Grid.RowSpan="2" Margin="0,7,1,1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="1"/>
          <Border Grid.Row="0" HorizontalAlignment="Left" Margin="7,0,0,0" Padding="2,0" Background="{DynamicResource K_Face}">
            <ContentPresenter ContentSource="Header"/>
          </Border>
          <ContentPresenter Grid.Row="1" Margin="8,4,8,8"/>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="TabControl">
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TabControl">
        <Grid>
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <TabPanel Grid.Row="0" IsItemsHost="True" Panel.ZIndex="1" Margin="2,0,2,-1"/>
          <Grid Grid.Row="1" Background="{DynamicResource K_Face}">
            <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
            <Border BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
            <Border Margin="1" BorderBrush="{DynamicResource K_Mid}" BorderThickness="1,1,0,0"/>
            <Border Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
            <ContentPresenter ContentSource="SelectedContent" Margin="8"/>
          </Grid>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="TabItem">
  <!-- I set the text colour on every container because the built-in Windows theme styles still paint it black underneath mine -->
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TabItem">
        <Grid x:Name="root" Background="{DynamicResource K_Face}" Margin="0,2,0,0">
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,0"/>
          <Border Margin="1,1,1,0" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,0"/>
          <ContentPresenter x:Name="hd" ContentSource="Header" Margin="8,3,8,3" HorizontalAlignment="Center"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsSelected" Value="True">
            <Setter TargetName="root" Property="Margin" Value="-2,0,-2,-1"/>
            <Setter TargetName="hd" Property="Margin" Value="10,4,10,5"/>
            <Setter Property="Panel.ZIndex" Value="2"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="DataGrid">
  <Setter Property="Background" Value="{DynamicResource K_Field}"/>
  <Setter Property="RowBackground" Value="{DynamicResource K_Field}"/>
  <Setter Property="Foreground" Value="{DynamicResource K_Text}"/>
  <Setter Property="BorderThickness" Value="0"/>
  <Setter Property="GridLinesVisibility" Value="None"/>
  <Setter Property="HeadersVisibility" Value="Column"/>
  <Setter Property="IsReadOnly" Value="True"/>
  <Setter Property="AutoGenerateColumns" Value="True"/>
  <Setter Property="CanUserAddRows" Value="False"/>
  <Setter Property="CanUserDeleteRows" Value="False"/>
  <Setter Property="SelectionMode" Value="Single"/>
  <Setter Property="SelectionUnit" Value="FullRow"/>
  <Setter Property="RowHeaderWidth" Value="0"/>
  <Setter Property="VerticalScrollBarVisibility" Value="Auto"/>
  <Setter Property="HorizontalScrollBarVisibility" Value="Auto"/>
</Style>

<Style TargetType="DataGridColumnHeader">
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridColumnHeader">
        <Grid Background="{DynamicResource K_Face}">
          <Border BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
          <Border BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
          <Border Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
          <ContentPresenter Margin="5,2,8,2" VerticalAlignment="Center"/>
          <Thumb x:Name="PART_RightHeaderGripper" HorizontalAlignment="Right" Width="6" Cursor="SizeWE">
            <Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="Transparent"/></ControlTemplate></Thumb.Template>
          </Thumb>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style TargetType="DataGridCell">
  <Setter Property="BorderThickness" Value="0"/>
  <Setter Property="Padding" Value="4,1"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridCell">
        <Border Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
          <ContentPresenter/>
        </Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsSelected" Value="True">
      <Setter Property="Background" Value="{DynamicResource K_Accent}"/>
      <Setter Property="Foreground" Value="{DynamicResource K_AccentText}"/>
    </Trigger>
  </Style.Triggers>
</Style>

<Style TargetType="GridSplitter">
  <Setter Property="Background" Value="{DynamicResource K_Face}"/>
</Style>
'@

$WindowXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="%TITLE%" Width="%W%" Height="%H%" MinWidth="%MINW%" MinHeight="%MINH%"
        WindowStartupLocation="CenterScreen" ResizeMode="%RESIZE%"
        Background="{DynamicResource K_Face}" Foreground="{DynamicResource K_Text}" FontFamily="Microsoft Sans Serif" FontSize="11"
        SnapsToDevicePixels="True" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="Aliased">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="22" ResizeBorderThickness="4" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
%STYLES%
  </Window.Resources>
  <Grid x:Name="Frame">
    <Border BorderBrush="{DynamicResource K_Mid}" BorderThickness="1,1,0,0"/>
    <Border BorderBrush="{DynamicResource K_Dk}" BorderThickness="0,0,1,1"/>
    <Border Margin="1" BorderBrush="{DynamicResource K_Hi}" BorderThickness="1,1,0,0"/>
    <Border Margin="1" BorderBrush="{DynamicResource K_Sh}" BorderThickness="0,0,1,1"/>
    <DockPanel Margin="4">
      <Grid DockPanel.Dock="Top" Height="18" Background="{DynamicResource K_Accent}">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="3,0">
          <Canvas Width="16" Height="14">
            <Rectangle Canvas.Left="1" Canvas.Top="0" Width="13" Height="10" Fill="{DynamicResource K_Face}" Stroke="{DynamicResource K_Text}" StrokeThickness="1"/>
            <Rectangle Canvas.Left="3" Canvas.Top="2" Width="9" Height="6" Fill="{DynamicResource K_Icon}"/>
            <Rectangle Canvas.Left="4" Canvas.Top="11" Width="7" Height="2" Fill="{DynamicResource K_Face}" Stroke="{DynamicResource K_Text}" StrokeThickness="1"/>
          </Canvas>
          <TextBlock Text="%TITLE%" Foreground="{DynamicResource K_AccentText}" FontWeight="Bold" Margin="4,0,0,0"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,2,0">
          <Button x:Name="CapMin" Style="{StaticResource CapBtn}" WindowChrome.IsHitTestVisibleInChrome="True" Visibility="%CAPS%">
            <Path Data="M1,6 L7,6 L7,8 L1,8 Z" Fill="{DynamicResource K_Text}"/>
          </Button>
          <Button x:Name="CapMax" Style="{StaticResource CapBtn}" WindowChrome.IsHitTestVisibleInChrome="True" Visibility="%CAPS%">
            <Path Data="M0,0 L9,0 L9,8 L0,8 Z M1,2 L8,2 L8,7 L1,7 Z" Fill="{DynamicResource K_Text}"/>
          </Button>
          <Button x:Name="CapClose" Style="{StaticResource CapBtn}" WindowChrome.IsHitTestVisibleInChrome="True" Margin="2,0,0,0">
            <Path Data="M0,0 L2,0 L4,2 L6,0 L8,0 L5,3.5 L8,7 L6,7 L4,5 L2,7 L0,7 L3,3.5 Z" Fill="{DynamicResource K_Text}"/>
          </Button>
        </StackPanel>
      </Grid>
%BODY%
    </DockPanel>
  </Grid>
</Window>
'@

# I keep both colour schemes here so the whole app can flip between them without rebuilding anything
$script:Themes = @{
    Light = @{ Face = '#E6DCC5'; Hi = '#FFFDF5'; Mid = '#F2EBDA'; Sh = '#A39880'; Dk = '#3C3428'; Field = '#FFFDF5'
               Text = '#3C3428'; Muted = '#6B5F4D'; Accent = '#8B5E3C'; AccentText = '#FFFDF5'; Err = '#800000'; Icon = '#B08A5A' }
    Dark  = @{ Face = '#2E2A24'; Hi = '#5C5447'; Mid = '#433C33'; Sh = '#1A1713'; Dk = '#0A0907'; Field = '#1F1C18'
               Text = '#EADFC8'; Muted = '#A89C84'; Accent = '#A8744A'; AccentText = '#FFF6E6'; Err = '#FF8A7A'; Icon = '#A8744A' }
}
$script:ThemeName = Get-KatsoPref -Name 'Theme' -Default 'Light'
if (-not $script:Themes.ContainsKey($script:ThemeName)) { $script:ThemeName = 'Light' }

function New-KatsoBrush([string]$Hex) {
    # I use ::new here and not New-Object, New-Object hands back a PSObject wrapper that WPF can't use as a brush
    $b = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color][Windows.Media.ColorConverter]::ConvertFromString($Hex))
    $b.Freeze()
    return $b
}

function Set-KatsoTheme($Win, [string]$Name = $script:ThemeName) {
    $t = $script:Themes[$Name]
    # I cast to Brush on the way in because a brush coming out of a function is wrapped in a PSObject,
    # and WPF then only sees its text like #FF8B5E3C and refuses it as a Background
    foreach ($k in $t.Keys) { $Win.Resources["K_$k"] = [Windows.Media.Brush](New-KatsoBrush $t[$k]) }
    # I set the selection colours from code because declaring these in XAML is what crashed Windows PowerShell before
    $Win.Resources[[Windows.SystemColors]::HighlightBrushKey] = [Windows.Media.Brush](New-KatsoBrush $t.Accent)
    $Win.Resources[[Windows.SystemColors]::HighlightTextBrushKey] = [Windows.Media.Brush](New-KatsoBrush $t.AccentText)
    # anything still using Windows' default text colour gets the theme one, so nothing ends up black in dark mode
    $Win.Resources[[Windows.SystemColors]::ControlTextBrushKey] = [Windows.Media.Brush](New-KatsoBrush $t.Text)
    $Win.Resources[[Windows.SystemColors]::WindowTextBrushKey] = [Windows.Media.Brush](New-KatsoBrush $t.Text)
    $Win.Resources[[Windows.SystemColors]::GrayTextBrushKey] = [Windows.Media.Brush](New-KatsoBrush $t.Muted)
    # the old-school checkerboard behind scrollbars, built in code so it can follow the theme
    $g = New-Object Windows.Media.DrawingGroup
    $g.Children.Add([Windows.Media.GeometryDrawing]::new((New-KatsoBrush $t.Face), $null, [Windows.Media.Geometry]::Parse('M0,0 L2,0 L2,2 L0,2 Z')))
    $g.Children.Add([Windows.Media.GeometryDrawing]::new((New-KatsoBrush $t.Mid), $null, [Windows.Media.Geometry]::Parse('M0,0 L1,0 L1,1 L0,1 Z M1,1 L2,1 L2,2 L1,2 Z')))
    $d = [Windows.Media.DrawingBrush]::new($g)
    $d.TileMode = 'Tile'; $d.Viewport = [Windows.Rect]::new(0, 0, 2, 2); $d.ViewportUnits = 'Absolute'
    $d.Freeze()
    $Win.Resources['Dither'] = [Windows.Media.Brush]$d
}

function New-Win95Window {
    param([string]$Title, [string]$Body, [int]$Width = 400, [int]$Height = 200, [switch]$Dialog)
    $x = $WindowXaml.Replace('%STYLES%', $Styles).Replace('%BODY%', $Body).Replace('%TITLE%', [Security.SecurityElement]::Escape($Title))
    $x = $x.Replace('%W%', "$Width").Replace('%H%', "$Height")
    if ($Dialog) {
        $x = $x.Replace('%MINW%', "$Width").Replace('%MINH%', "$Height").Replace('%RESIZE%', 'NoResize').Replace('%CAPS%', 'Collapsed')
    } else {
        $x = $x.Replace('%MINW%', '900').Replace('%MINH%', '560').Replace('%RESIZE%', 'CanResize').Replace('%CAPS%', 'Visible')
    }
    try {
        $win = [Windows.Markup.XamlReader]::Parse($x)
    } catch {
        # I dig out every inner error here because WPF's top level message never says what actually broke
        $e = $_.Exception; $msgs = @()
        while ($e) { $msgs += $e.Message; $e = $e.InnerException }
        throw ("Katso couldn't build the '$Title' window:`n" + ($msgs -join "`n"))
    }
    Set-KatsoTheme $win
    $win.FindName('CapClose').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).Close() })
    $win.FindName('CapMin').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).WindowState = 'Minimized' })
    $win.FindName('CapMax').Add_Click({ param($s, $e)
        $w = [Windows.Window]::GetWindow($s)
        if ($w.WindowState -eq 'Maximized') { $w.WindowState = 'Normal' } else { $w.WindowState = 'Maximized' } })
    $win.Add_StateChanged({ param($s, $e)
        # I added this because a borderless window hangs off the screen edges when you maximize it
        if ($s.WindowState -eq 'Maximized') { $s.FindName('Frame').Margin = '7' } else { $s.FindName('Frame').Margin = '0' } })
    return $win
}

function Get-IconXaml {
    param([ValidateSet('info','warn','error','question')][string]$Kind)
    switch ($Kind) {
        'warn'     { '<Grid Width="34" Height="32"><Path Data="M17,1 L33,31 L1,31 Z" Fill="Yellow" Stroke="{DynamicResource K_Text}" StrokeThickness="1"/><TextBlock Text="!" FontSize="20" FontWeight="Bold" HorizontalAlignment="Center" Margin="0,6,0,0"/></Grid>' }
        'error'    { '<Grid Width="32" Height="32"><Ellipse Fill="Red" Stroke="{DynamicResource K_Err}" StrokeThickness="1"/><Path Data="M10,8 L16,14 L22,8 L24,10 L18,16 L24,22 L22,24 L16,18 L10,24 L8,22 L14,16 L8,10 Z" Fill="{DynamicResource K_Field}"/></Grid>' }
        'question' { '<Grid Width="32" Height="32"><Ellipse Fill="{DynamicResource K_Field}" Stroke="{DynamicResource K_Text}" StrokeThickness="1"/><TextBlock Text="?" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource K_Accent}" HorizontalAlignment="Center"/></Grid>' }
        default    { '<Grid Width="32" Height="32"><Ellipse Fill="{DynamicResource K_Field}" Stroke="{DynamicResource K_Text}" StrokeThickness="1"/><TextBlock Text="i" FontFamily="Times New Roman" FontSize="22" FontWeight="Bold" Foreground="{DynamicResource K_Accent}" HorizontalAlignment="Center"/></Grid>' }
    }
}

function Show-Win95Dialog {
    param([string]$Title = 'Katso', [string]$Text, [string[]]$Buttons = @('OK'), [string]$Icon = 'info')
    $btnXaml = ($Buttons | ForEach-Object -Begin { $i = 0 } -Process {
        $isDef = if ($i -eq 0) { 'IsDefault="True"' } else { '' }
        $isCan = if ($_ -in 'Cancel','No' -or $Buttons.Count -eq 1) { 'IsCancel="True"' } else { '' }
        '<Button Tag="{0}" Content="{0}" {1} {2}/>' -f [Security.SecurityElement]::Escape($_), $isDef, $isCan
        $i++ }) -join ''
    $body = @"
<Grid Margin="12,14,12,10">
  <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
  <ContentControl Grid.Row="0" Grid.Column="0" VerticalAlignment="Top" Margin="0,0,14,0">$(Get-IconXaml $Icon)</ContentControl>
  <TextBlock x:Name="DlgText" Grid.Row="0" Grid.Column="1" TextWrapping="Wrap" VerticalAlignment="Top"/>
  <StackPanel x:Name="DlgButtons" Grid.Row="1" Grid.ColumnSpan="2" Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,14,0,0">$btnXaml</StackPanel>
</Grid>
"@
    $lines = [math]::Max(1, [math]::Ceiling($Text.Length / 52) + ($Text.Split("`n").Count - 1))
    try { $d = New-Win95Window -Title $Title -Body $body -Width 420 -Height ([math]::Min(520, 120 + 15 * $lines)) -Dialog }
    catch {
        # if my styled dialog can't be built I still want you to see the message
        [void][Windows.MessageBox]::Show($Text, $Title)
        return $Buttons[0]
    }
    $d.FindName('DlgText').Text = $Text
    $d.Tag = $null
    foreach ($b in $d.FindName('DlgButtons').Children) {
        $b.Add_Click({ param($s, $e) $w = [Windows.Window]::GetWindow($s); $w.Tag = $s.Tag; $w.Close() })
    }
    if ($script:W -and $script:W.IsVisible) { $d.Owner = $script:W; $d.WindowStartupLocation = 'CenterOwner' }
    [void]$d.ShowDialog()
    if ($null -eq $d.Tag) { return $Buttons[-1] }
    return [string]$d.Tag
}

function Confirm-Katso([string]$Text) { (Show-Win95Dialog -Title 'Katso - Please confirm' -Text $Text -Buttons 'Yes', 'No' -Icon question) -eq 'Yes' }

#endregion

#region ------------------------------------------------------------ Config and password gate

try { $cfg = Get-KatsoConfig } catch {
    Show-Win95Dialog -Title 'Katso - Setup problem' -Text $_.Exception.Message -Icon error | Out-Null
    exit 1
}
$RunningAs = [Security.Principal.WindowsIdentity]::GetCurrent().Name

$loginBody = @'
<Grid Margin="12,12,12,10">
  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
  <Canvas Grid.RowSpan="3" Width="36" Height="36" Margin="0,0,14,0" VerticalAlignment="Top">
    <Ellipse Canvas.Left="1" Canvas.Top="4" Width="16" Height="16" Fill="Gold" Stroke="{DynamicResource K_Text}"/>
    <Ellipse Canvas.Left="6" Canvas.Top="9" Width="6" Height="6" Fill="{DynamicResource K_Face}" Stroke="{DynamicResource K_Text}"/>
    <Rectangle Canvas.Left="16" Canvas.Top="10" Width="18" Height="4" Fill="Gold" Stroke="{DynamicResource K_Text}"/>
    <Rectangle Canvas.Left="27" Canvas.Top="13" Width="3" Height="6" Fill="Gold" Stroke="{DynamicResource K_Text}"/>
    <Rectangle Canvas.Left="22" Canvas.Top="13" Width="3" Height="5" Fill="Gold" Stroke="{DynamicResource K_Text}"/>
  </Canvas>
  <TextBlock Grid.Column="1" Grid.Row="0" TextWrapping="Wrap" Text="Type the Katso password to unlock the helpdesk toolkit."/>
  <TextBlock x:Name="LoginUser" Grid.Column="1" Grid.Row="1" Margin="0,6,0,0" Foreground="{DynamicResource K_Muted}"/>
  <DockPanel Grid.Column="1" Grid.Row="2" Margin="0,10,0,0">
    <TextBlock Text="Password:" Width="62"/>
    <PasswordBox x:Name="LoginPwd"/>
  </DockPanel>
  <DockPanel Grid.Row="3" Grid.ColumnSpan="2" Margin="0,12,0,0" VerticalAlignment="Bottom" LastChildFill="False">
    <TextBlock x:Name="LoginErr" DockPanel.Dock="Left" Foreground="{DynamicResource K_Err}" FontWeight="Bold"/>
    <Button x:Name="LoginCancel" DockPanel.Dock="Right" Content="Cancel" IsCancel="True" Margin="0"/>
    <Button x:Name="LoginOk" DockPanel.Dock="Right" Content="OK" IsDefault="True"/>
  </DockPanel>
</Grid>
'@
function Stop-KatsoStartup([string]$Message) {
    # I fall back to a plain Windows message box here so a broken window never turns into a wall of red text
    Write-Host $Message -ForegroundColor Red
    try { [void][Windows.MessageBox]::Show($Message, 'Katso - startup problem') } catch { }
    exit 1
}
# I only show the lock screen if someone actually set a password in Settings, out of the box Katso just opens
if (Test-KatsoPasswordSet) {
try { $login = New-Win95Window -Title 'Welcome to Katso' -Body $loginBody -Width 400 -Height 190 -Dialog } catch { Stop-KatsoStartup $_.Exception.Message }
$login.FindName('LoginUser').Text = "Windows user: $RunningAs"
$script:LoginTries = 0
$script:Unlocked = $false
$login.FindName('LoginOk').Add_Click({
    $pw = $login.FindName('LoginPwd')
    if (Test-KatsoPassword -Password $pw.SecurePassword) {
        $script:Unlocked = $true
        Write-KatsoLog 'Unlocked'
        $login.Close()
    } else {
        $script:LoginTries++
        Write-KatsoLog "Wrong password attempt $script:LoginTries"
        if ($script:LoginTries -ge 5) { $login.Close(); return }
        $login.FindName('LoginErr').Text = "Wrong password ($script:LoginTries of 5)."
        $pw.Clear(); $pw.Focus()
    }
})
$login.FindName('LoginCancel').Add_Click({ $login.Close() })
$login.Add_ContentRendered({ $login.FindName('LoginPwd').Focus() })
[void]$login.ShowDialog()
if (-not $script:Unlocked) { exit 0 }
}

#endregion

#region ------------------------------------------------------------ Main window

$mainBody = @'
<Grid>
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>

  <DockPanel Grid.Row="0" Margin="2,4,2,6">
    <Image x:Name="ImgSig" DockPanel.Dock="Right" Stretch="Fill" Margin="0,0,6,0" VerticalAlignment="Center"
           RenderOptions.BitmapScalingMode="NearestNeighbor" ToolTip="Katso - made by CD"/>
  <StackPanel Orientation="Horizontal">
    <Button x:Name="BtnScan" Content="Scan networks"/>
    <Button x:Name="BtnEnrich" Content="Get PC details"/>
    <Button x:Name="BtnHostScan" Content="Scan services" ToolTip="Read-only look at what each host runs: servers, BMC/IPMI, printers, web UIs"/>
    <Button x:Name="BtnExport" Content="Export CSV..."/>
    <Button x:Name="BtnLog" Content="Activity log"/>
    <Button x:Name="BtnSettings" Content="Settings..."/>
    <Button x:Name="BtnRunAs" Content="Run as..."/>
    <Button x:Name="BtnTheme" Content="Dark mode"/>
    <Button x:Name="BtnAbout" Content="About"/>
  </StackPanel>
  </DockPanel>

  <Grid Grid.Row="1">
    <Grid.ColumnDefinitions><ColumnDefinition Width="330" MinWidth="220"/><ColumnDefinition Width="6"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

    <GroupBox Grid.Column="0" Header="Computer Library">
      <DockPanel>
        <DockPanel DockPanel.Dock="Top" Margin="0,2,0,6">
          <TextBlock Text="Find:" Width="34"/>
          <TextBox x:Name="TxtFilter"/>
        </DockPanel>
        <TextBlock x:Name="LblLib" DockPanel.Dock="Bottom" Margin="0,4,0,0" Text="No scan yet."/>
        <ContentControl Style="{StaticResource Sunken}">
          <DataGrid x:Name="GridLib"/>
        </ContentControl>
      </DockPanel>
    </GroupBox>

    <GridSplitter Grid.Column="1" HorizontalAlignment="Stretch"/>

    <DockPanel Grid.Column="2">
      <DockPanel DockPanel.Dock="Top" Margin="0,4,0,6">
        <TextBlock Text="Computer:" Margin="0,0,6,0"/>
        <TextBox x:Name="TxtTarget" Width="200"/>
        <Button x:Name="BtnCheck" Content="Check" Margin="6,0,5,0"/>
        <TextBlock x:Name="LblTarget" Foreground="{DynamicResource K_Accent}" FontWeight="Bold"/>
      </DockPanel>
      <TabControl x:Name="Tabs">

        <TabItem Header="Overview">
          <DockPanel>
            <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,6">
              <Button x:Name="BtnDiag" Content="Run diagnostic scan"/>
              <Button x:Name="BtnCopyReport" Content="Copy report"/>
            </StackPanel>
            <TextBox x:Name="TxtReport" IsReadOnly="True" TextWrapping="NoWrap" AcceptsReturn="True" VerticalContentAlignment="Top"
                     FontFamily="Lucida Console" FontSize="11" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
                     Text="Pick a computer on the left (or type one), then run a diagnostic scan."/>
          </DockPanel>
        </TabItem>

        <TabItem Header="Task Manager">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
              <Button x:Name="BtnProcRefresh" Content="Refresh"/>
              <Button x:Name="BtnProcKill" Content="End Process"/>
              <Button x:Name="BtnProcRestart" Content="Restart App"/>
              <TextBlock Text="Find:" Margin="8,0,6,0"/>
              <TextBox x:Name="TxtProcFilter"/>
            </DockPanel>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridProc"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Services">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
              <Button x:Name="BtnSvcRefresh" Content="Refresh"/>
              <Button x:Name="BtnSvcStart" Content="Start"/>
              <Button x:Name="BtnSvcStop" Content="Stop"/>
              <Button x:Name="BtnSvcRestart" Content="Restart"/>
              <TextBlock Text="Find:" Margin="8,0,6,0"/>
              <TextBox x:Name="TxtSvcFilter"/>
            </DockPanel>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridSvc"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Users">
          <DockPanel>
            <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,6">
              <Button x:Name="BtnUsrRefresh" Content="Query users"/>
              <Button x:Name="BtnUsrLogoff" Content="Log Off"/>
            </StackPanel>
            <GroupBox DockPanel.Dock="Bottom" Header="Send a pop-up message (selected session, or all if none selected)">
              <DockPanel>
                <Button x:Name="BtnMsg" DockPanel.Dock="Right" Content="Send" Margin="6,0,0,0"/>
                <TextBox x:Name="TxtMsg" Text="IT support is working on your PC. Please save your work."/>
              </DockPanel>
            </GroupBox>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridUsr"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Disks">
          <DockPanel>
            <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,6">
              <Button x:Name="BtnDiskRefresh" Content="Check disk space"/>
            </StackPanel>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridDisk"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Software">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
              <Button x:Name="BtnSw" Content="Installed programs"/>
              <Button x:Name="BtnKb" Content="Windows updates"/>
              <Button x:Name="BtnPrn" Content="Printers"/>
              <TextBlock Text="Find:" Margin="8,0,6,0"/>
              <TextBox x:Name="TxtSwFilter"/>
            </DockPanel>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridSw"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Intel AMT">
          <DockPanel>
            <GroupBox DockPanel.Dock="Top" Header="AMT login">
              <StackPanel>
                <DockPanel Margin="0,2,0,4">
                  <TextBlock Text="User name:" Width="80"/>
                  <TextBlock x:Name="LblAmtUser" Text="admin" FontWeight="Bold"/>
                </DockPanel>
                <DockPanel>
                  <TextBlock Text="Password:" Width="80"/>
                  <PasswordBox x:Name="PwdAmt" Width="200" HorizontalAlignment="Left"/>
                  <TextBlock x:Name="LblAmtMode" Margin="10,0,0,0" Foreground="{DynamicResource K_Muted}"/>
                </DockPanel>
              </StackPanel>
            </GroupBox>
            <GroupBox DockPanel.Dock="Top" Header="Power">
              <WrapPanel>
                <Button x:Name="BtnAmtState" Content="Power state" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtOn" Content="Power On" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtShutdown" Content="Graceful Shutdown" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtRestart" Content="Graceful Restart" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtReset" Content="Hard Reset" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtCycle" Content="Power Cycle" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtOff" Content="Power Off (hard)" Margin="0,0,5,5"/>
                <Button x:Name="BtnAmtWeb" Content="Open AMT web page" Margin="0,0,5,5"/>
              </WrapPanel>
            </GroupBox>
            <TextBox x:Name="TxtAmtLog" IsReadOnly="True" TextWrapping="Wrap" VerticalContentAlignment="Top" VerticalScrollBarVisibility="Auto"/>
          </DockPanel>
        </TabItem>

        <TabItem Header="Tools">
          <DockPanel>
            <GroupBox DockPanel.Dock="Top" Header="Connect">
              <WrapPanel>
                <Button x:Name="BtnRdp" Content="Remote Desktop" Margin="0,0,5,5"/>
                <Button x:Name="BtnMsra" Content="Remote Assistance" Margin="0,0,5,5"/>
                <Button x:Name="BtnCompMgmt" Content="Computer Management" Margin="0,0,5,5"/>
                <Button x:Name="BtnEvt" Content="Event Viewer" Margin="0,0,5,5"/>
                <Button x:Name="BtnShare" Content="Browse C$" Margin="0,0,5,5"/>
              </WrapPanel>
            </GroupBox>
            <GroupBox DockPanel.Dock="Top" Header="Actions">
              <WrapPanel>
                <Button x:Name="BtnGp" Content="Group Policy update" Margin="0,0,5,5"/>
                <Button x:Name="BtnRestart" Content="Restart (2 min warning)" Margin="0,0,5,5"/>
                <Button x:Name="BtnRestartCancel" Content="Cancel restart" Margin="0,0,5,5"/>
                <Button x:Name="BtnWol" Content="Wake-on-LAN" Margin="0,0,5,5"/>
                <Button x:Name="BtnPorts" Content="Connectivity check" Margin="0,0,5,5"/>
              </WrapPanel>
            </GroupBox>
            <ContentControl Style="{StaticResource Sunken}"><DataGrid x:Name="GridTool"/></ContentControl>
          </DockPanel>
        </TabItem>

        <TabItem Header="Install">
          <StackPanel>
            <GroupBox Header="Install from a network share over SSH">
              <StackPanel>
                <DockPanel Margin="0,2,0,6">
                  <TextBlock Text="Account:" Width="80"/>
                  <TextBox x:Name="TxtSshUser" Width="220" HorizontalAlignment="Left"/>
                </DockPanel>
                <DockPanel Margin="0,0,0,6">
                  <TextBlock Text="Installer:" Width="80"/>
                  <Button x:Name="BtnInstBrowse" DockPanel.Dock="Right" Content="Browse..." Margin="6,0,0,0"/>
                  <TextBox x:Name="TxtInstPath" Text="\\server\share\apps\install.bat"/>
                </DockPanel>
                <StackPanel Orientation="Horizontal" Margin="80,4,0,0">
                  <Button x:Name="BtnInstRun" Content="Run install on target"/>
                  <Button x:Name="BtnSshShell" Content="Open SSH console"/>
                </StackPanel>
              </StackPanel>
            </GroupBox>
            <TextBlock TextWrapping="Wrap" Foreground="{DynamicResource K_Muted}" Margin="2,4,2,0"
                       Text="A console window opens and ssh asks for the account's password there. Katso never sees or saves it. On the target this runs: pushd to the share folder, run the .bat / .cmd (or msiexec /qn for .msi), popd. The target PC needs the OpenSSH Server feature turned on, and it must be inside your allowed networks."/>
          </StackPanel>
        </TabItem>

      </TabControl>
    </DockPanel>
  </Grid>

  <Grid Grid.Row="2" Margin="0,4,0,0">
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <ContentControl Grid.Column="0" Style="{StaticResource StatusCell}"><TextBlock x:Name="LblStatus" Text="Ready."/></ContentControl>
    <ContentControl Grid.Column="1" Style="{StaticResource StatusCell}"><TextBlock x:Name="LblScope"/></ContentControl>
    <ContentControl Grid.Column="2" Style="{StaticResource StatusCell}" Margin="0,0,14,0"><TextBlock x:Name="LblUser"/></ContentControl>
  </Grid>
</Grid>
'@

try { $script:W = New-Win95Window -Title 'Katso - Helpdesk Toolkit' -Body $mainBody -Width 1180 -Height 720 } catch { Stop-KatsoStartup $_.Exception.Message }
$c = @{}
foreach ($n in 'BtnScan','BtnEnrich','BtnHostScan','BtnTheme','BtnExport','BtnLog','BtnSettings','BtnRunAs','TxtSshUser','TxtInstPath','BtnInstBrowse','BtnInstRun','BtnSshShell','BtnAbout','TxtFilter','LblLib','GridLib','TxtTarget','BtnCheck','LblTarget','Tabs',
               'BtnDiag','BtnCopyReport','TxtReport','BtnProcRefresh','BtnProcKill','BtnProcRestart','TxtProcFilter','GridProc',
               'BtnSvcRefresh','BtnSvcStart','BtnSvcStop','BtnSvcRestart','TxtSvcFilter','GridSvc',
               'BtnUsrRefresh','BtnUsrLogoff','BtnMsg','TxtMsg','GridUsr','BtnDiskRefresh','GridDisk',
               'BtnSw','BtnKb','BtnPrn','TxtSwFilter','GridSw','PwdAmt','LblAmtMode','BtnAmtState','BtnAmtOn','BtnAmtShutdown',
               'BtnAmtRestart','BtnAmtReset','BtnAmtCycle','BtnAmtOff','BtnAmtWeb','TxtAmtLog',
               'BtnRdp','BtnMsra','BtnCompMgmt','BtnEvt','BtnShare','BtnGp','BtnRestart','BtnRestartCancel','BtnWol','BtnPorts','GridTool',
               'LblStatus','LblScope','LblUser','LblAmtUser','ImgSig') {
    $c[$n] = $script:W.FindName($n)
    if (-not $c[$n]) { throw "UI element $n missing" }
}
function Update-ScopeLabels {
    $script:cfg = Get-KatsoConfig
    $c.LblScope.Text = 'Scope: ' + ((Get-KatsoScopeText) -join '  |  ')
    $c.LblAmtMode.Text = if ($script:cfg.AmtUseTls) { 'Port 16993 (TLS)' } else { 'Port 16992' }
    $c.LblAmtUser.Text = $script:cfg.AmtUser
}
$c.LblUser.Text  = if ($NetUser) { "Running as $RunningAs  |  network as $NetUser" } else { "Running as $RunningAs" }
$c.TxtSshUser.Text = Get-KatsoPref -Name 'SshUser' -Default ''
Update-ScopeLabels

#endregion

#region ------------------------------------------------------------ CD signature

# My little signature, a cream pixel floppy with my initials on it. I draw every pixel in code so there are no image files to lose
# Flip $SignatureStyle to 'A' (spinning CD letters) or 'C' (floppy shutter) if I ever want the other ones back
$SignatureStyle = 'B'

function Get-SigFloppy([int]$Shutter, [bool]$Back) {
    $P = @{}
    for ($y = 0; $y -lt 16; $y++) {
        for ($x = 0; $x -lt 16; $x++) {
            if (($x - $y) -ge 14) { continue }   # I cut the corner off like a real floppy
            $edge = ($x -eq 0 -or $y -eq 0 -or $y -eq 15 -or $x -eq 15 -or ($x - $y) -eq 13)
            if ($edge) { $col = '3C3020' } elseif ($x -eq 1 -or $y -eq 1) { $col = 'E4D3AC' } elseif ($x -eq 14 -or $y -eq 14) { $col = '9A8258' } else { $col = 'C4AE82' }
            $P["$x,$y"] = $col
        }
    }
    if (-not $Back) {
        for ($y = 8; $y -le 14; $y++) { for ($x = 2; $x -le 13; $x++) { $P["$x,$y"] = 'FFFDF5' } }
        for ($x = 2; $x -le 13; $x++) { $P["$x,8"] = 'C03030' }
        $C = '###', '#..', '#..', '#..', '###'
        $D = '##.', '#.#', '#.#', '#.#', '##.'
        for ($j = 0; $j -lt 5; $j++) {
            for ($i = 0; $i -lt 3; $i++) {
                if ($C[$j][$i] -eq '#') { $P["$(4 + $i),$(10 + $j)"] = '3C2A1E' }
                if ($D[$j][$i] -eq '#') { $P["$(9 + $i),$(10 + $j)"] = '3C2A1E' }
            }
        }
        $P['1,14'] = '000000'
    } else {
        for ($y = 5; $y -le 11; $y++) {
            for ($x = 5; $x -le 11; $x++) {
                $d = [math]::Sqrt([math]::Pow($x + 0.5 - 8.5, 2) + [math]::Pow($y + 0.5 - 8.5, 2))
                if ($d -lt 1.2) { $P["$x,$y"] = '303030' }
                elseif ($d -lt 3.2) { if (($x + $y) % 5) { $P["$x,$y"] = 'C8C8C8' } else { $P["$x,$y"] = 'E8E8E8' } }
            }
        }
    }
    for ($y = 0; $y -le 5; $y++) {
        for ($x = 4; $x -le 11; $x++) {
            if (-not $Back -and $Shutter -and $x -lt (4 + $Shutter)) { $P["$x,$y"] = '7A5230' }
            elseif ($y -lt 5) { $P["$x,$y"] = 'C8C8C8' } else { $P["$x,$y"] = '909090' }
        }
    }
    $half = [math]::Floor($Shutter / 2)
    for ($y = 1; $y -le 4; $y++) {
        foreach ($x in (8 + $half), (9 + $half)) { if ($x -lt 12) { $P["$x,$y"] = '303030' } }
    }
    return $P
}

function Get-SigSpin($Src, [int]$W, [int]$H, [double]$Cx, [double]$S) {
    # I fake the 3D spin by squashing the sprite sideways, a negative squash shows the back, old PS1 trick
    if ([math]::Abs($S) -lt 0.12) { if ($S -ge 0) { $S = 0.12 } else { $S = -0.12 } }
    $out = @{}
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $col = [math]::Floor(($x + 0.5 - $W / 2) / $S + $Cx)
            $k = "$col,$y"
            if ($Src.ContainsKey($k)) { $out["$x,$y"] = $Src[$k] }
        }
    }
    return $out
}

function Add-SigGlint($Px, $G) {
    if ($null -eq $G) { return $Px }
    $out = @{}
    foreach ($k in $Px.Keys) {
        $xy = $k.Split(','); $v = $Px[$k]
        $t = [int]$xy[0] - [int]$xy[1] * 0.6
        if ($t -ge $G -and $t -lt ($G + 1.6) -and $v -ne '303030') { $out[$k] = 'FFFFFF' } else { $out[$k] = $v }
    }
    return $out
}

function Add-SigShadow($Px, [int]$W, [int]$H) {
    $out = @{}
    foreach ($k in $Px.Keys) { $out[$k] = $Px[$k] }
    foreach ($k in @($Px.Keys)) {
        $xy = $k.Split(','); $x = [int]$xy[0] + 1; $y = [int]$xy[1] + 1
        if (-not $Px.ContainsKey("$x,$y") -and $x -lt $W -and $y -lt $H) { $out["$x,$y"] = '8A7D66' }
    }
    return $out
}

function New-KatsoSignatureFrames([string]$Style = 'B') {
    $frames = New-Object System.Collections.Generic.List[object]
    $glyph = '.#####..######.', '##...##.##...##', '##......##...##', '##......##...##', '##......##...##',
             '##......##...##', '##......##...##', '##...##.##...##', '.#####..######.'
    $front = 'FFFFFF', 'E0F0FF', 'A8D8FF', '70B8F0', '4090E0', '2868C0', '1848A0', '103080', '082060'
    $backC = 'E0E0E0', 'C8C8C8', 'B0B0B0', '989898', '808080', '707070', '606060', '505050', '404040'
    $seqC  = @(0, 0, 0, 0, 1, 2, 3, 4, 4, 4, 4, 4, 4, 3, 2, 1) + @(0) * 20
    for ($f = 0; $f -lt 36; $f++) {
        $g = $null
        switch ($Style) {
            'A' {
                $W = 19; $H = 13
                $s = if ($f -lt 16) { [math]::Cos(2 * [math]::PI * $f / 16) } else { 1.0 }
                $ss = $s; if ([math]::Abs($ss) -lt 0.12) { if ($ss -ge 0) { $ss = 0.12 } else { $ss = -0.12 } }
                $px = @{}
                for ($y = 0; $y -lt $H; $y++) {
                    $ly = $y - 2
                    if ($ly -lt 0 -or $ly -gt 8) { continue }
                    for ($x = 0; $x -lt $W; $x++) {
                        $col = [math]::Floor(($x + 0.5 - 9.5) / $ss + 7.5)
                        if ($col -ge 0 -and $col -lt 15 -and $glyph[$ly][$col] -eq '#') {
                            if ($s -ge 0) { $px["$x,$y"] = $front[$ly] } else { $px["$x,$y"] = $backC[$ly] }
                        }
                    }
                }
                if ($f -ge 16 -and $f -lt 28) { $g = ($f - 16) * 2 - 4 }
            }
            'C' {
                $W = 18; $H = 17
                $src = Get-SigFloppy -Shutter $seqC[$f] -Back $false
                $px = @{}
                foreach ($k in $src.Keys) { $xy = $k.Split(','); $px["$([int]$xy[0] + 1),$($xy[1])"] = $src[$k] }
                if ($f -ge 18 -and $f -lt 32) { $g = ($f - 18) * 2 - 4 }
            }
            default {
                $W = 18; $H = 17
                $s = if ($f -lt 16) { [math]::Cos(2 * [math]::PI * $f / 16) } else { 1.0 }
                $src = Get-SigFloppy -Shutter 0 -Back ($s -lt 0)
                $px = Get-SigSpin $src 18 16 8.0 $s
                if ($f -ge 16 -and $f -lt 30) { $g = ($f - 16) * 2 - 4 }
            }
        }
        $px = Add-SigShadow (Add-SigGlint $px $g) $W $H
        $buf = New-Object byte[] ($W * $H * 4)
        foreach ($k in $px.Keys) {
            $xy = $k.Split(','); $x = [int]$xy[0]; $y = [int]$xy[1]
            if ($x -lt 0 -or $y -lt 0 -or $x -ge $W -or $y -ge $H) { continue }
            $hex = $px[$k]; $o = ($y * $W + $x) * 4
            $buf[$o]     = [Convert]::ToByte($hex.Substring(4, 2), 16)
            $buf[$o + 1] = [Convert]::ToByte($hex.Substring(2, 2), 16)
            $buf[$o + 2] = [Convert]::ToByte($hex.Substring(0, 2), 16)
            $buf[$o + 3] = 255
        }
        $bmp = [Windows.Media.Imaging.BitmapSource]::Create($W, $H, 96, 96, [Windows.Media.PixelFormats]::Bgra32, $null, $buf, $W * 4)
        $bmp.Freeze()
        $frames.Add($bmp)
    }
    return , $frames.ToArray()
}

try {
    $script:SigFrames = New-KatsoSignatureFrames $SignatureStyle
    $c.ImgSig.Width  = $script:SigFrames[0].PixelWidth * 2
    $c.ImgSig.Height = $script:SigFrames[0].PixelHeight * 2
    $c.ImgSig.Source = $script:SigFrames[0]
    $script:SigIndex = 0
    $script:SigTimer = New-Object Windows.Threading.DispatcherTimer
    $script:SigTimer.Interval = [TimeSpan]::FromMilliseconds(80)
    $script:SigTimer.Add_Tick({
        $script:SigIndex = ($script:SigIndex + 1) % $script:SigFrames.Count
        $c.ImgSig.Source = $script:SigFrames[$script:SigIndex]
    })
    $script:SigTimer.Start()
} catch {
    # I'd rather lose the signature than have it stop the app from opening
    $c.ImgSig.Visibility = 'Collapsed'
}

#endregion

#region ------------------------------------------------------------ Background jobs (keeps the window responsive)

$iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
# I force Bypass on the background workers too, otherwise a strict machine policy could block the module in there
$iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass
$iss.ImportPSModule((Get-KatsoModulePath))
$script:Pool = [runspacefactory]::CreateRunspacePool(1, 6, $iss, $Host)
$script:Pool.ApartmentState = 'MTA'
$script:Pool.Open()
$script:Jobs = New-Object System.Collections.ArrayList

function Set-Status([string]$Text) { $c.LblStatus.Text = $Text }

function Get-InnerMessage($Err) {
    $e = if ($Err -is [Management.Automation.ErrorRecord]) { $Err.Exception } else { $Err }
    while ($e.InnerException -and ($e -is [Management.Automation.MethodInvocationException] -or $e.Message -match 'Exception calling')) { $e = $e.InnerException }
    return $e.Message
}

function Start-KatsoJob {
    param([string]$Command, [hashtable]$Params, [scriptblock]$OnDone, $State, [string]$Busy)
    $ps = [powershell]::Create()
    $ps.RunspacePool = $script:Pool
    [void]$ps.AddCommand($Command)
    foreach ($k in $Params.Keys) { [void]$ps.AddParameter($k, $Params[$k]) }
    $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); OnDone = $OnDone; State = $State; Busy = $Busy }
    [void]$script:Jobs.Add($job)
    Set-Status "$Busy..."
    $script:W.Cursor = [Windows.Input.Cursors]::AppStarting
}

$script:Timer = New-Object Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(150)
$script:Timer.Add_Tick({
    foreach ($j in @($script:Jobs)) {
        if (-not $j.Handle.IsCompleted) { continue }
        $script:Jobs.Remove($j)
        $result = @(); $err = $null
        try { $result = @($j.PS.EndInvoke($j.Handle)) } catch { $err = Get-InnerMessage $_ }
        if (-not $err -and $j.PS.Streams.Error.Count -gt 0 -and $result.Count -eq 0) { $err = Get-InnerMessage $j.PS.Streams.Error[0] }
        $j.PS.Dispose()
        try {
            & $j.OnDone $result $err $j.State
            if ($err) { Set-Status "$($j.Busy) failed: $err" } else { Set-Status "$($j.Busy) - done $(Get-Date -Format 'HH:mm:ss')." }
        } catch { Set-Status "Error: $($_.Exception.Message)" }
    }
    if ($script:Jobs.Count -eq 0) { $script:W.Cursor = $null }
})
$script:Timer.Start()

function Invoke-Safe([scriptblock]$Action) {
    try { & $Action } catch {
        Show-Win95Dialog -Title 'Katso' -Text (Get-InnerMessage $_) -Icon error | Out-Null
    }
}

function Show-JobError([string]$Err) {
    if ($Err) { Show-Win95Dialog -Title 'Katso' -Text $Err -Icon $(if ($Err -like 'BLOCKED*') { 'warn' } else { 'error' }) | Out-Null; return $true }
    return $false
}

#endregion

#region ------------------------------------------------------------ Helpers

function Get-Target {
    $t = $c.TxtTarget.Text.Trim()
    if (-not $t) { throw 'Pick a computer in the library, or type a name or IP address, first.' }
    [void](Resolve-KatsoTarget $t)   # I check scope right here so nothing even starts if it's out of bounds
    return $t
}

function Set-Grid($Grid, $Items) {
    # I strip out nulls here because an empty list in PowerShell can turn into a list holding one null,
    # and the grid crashes trying to build columns for it ("Value cannot be null, key")
    $Grid.ItemsSource = $null
    $clean = @($Items | Where-Object { $null -ne $_ })
    if ($clean.Count -gt 0) { $Grid.ItemsSource = $clean }
}

function Select-Filtered($Items, [string]$Filter) {
    if (-not $Filter) { return @($Items) }
    $f = [regex]::Escape($Filter)
    @($Items | Where-Object { ($_.PSObject.Properties.Value -join ' ') -match $f })
}

$script:LibAll = @(); $script:ProcAll = @(); $script:SvcAll = @(); $script:SwAll = @()

function Show-Library {
    $view = Select-Filtered $script:LibAll $c.TxtFilter.Text |
            Sort-Object @{ e = { -not $_.Online } }, Network, Name, IP |
            Select-Object @{ n = 'Name'; e = { $_.Name } }, IP, Network,
                          @{ n = 'Online'; e = { if ($_.Online) { 'Yes' } else { 'No' } } }, Kind, Services, User, Model, Serial, OS, AMT, MAC,
                          @{ n = 'Web page'; e = { $_.Web } }, @{ n = 'Last Seen'; e = { $_.LastSeen } }
    Set-Grid $c.GridLib $view
    $on = @($script:LibAll | Where-Object { $_.Online }).Count
    $c.LblLib.Text = "$($script:LibAll.Count) hosts in library, $on online."
}

function Get-LibEntry([string]$Target) {
    $script:LibAll | Where-Object { $_.Name -eq $Target -or $_.IP -eq $Target } | Select-Object -First 1
}

function Get-AmtPassword {
    if ($c.PwdAmt.SecurePassword.Length -eq 0) {
        $c.Tabs.SelectedIndex = 6
        $c.PwdAmt.Focus() | Out-Null
        throw "Type the AMT password for user '$((Get-KatsoConfig).AmtUser)' first."
    }
    return $c.PwdAmt.SecurePassword.Copy()
}

function Add-AmtLog([string]$Text) {
    $c.TxtAmtLog.AppendText(('{0:HH:mm:ss}  {1}' -f (Get-Date), $Text) + "`r`n")
    $c.TxtAmtLog.ScrollToEnd()
}

#endregion

#region ------------------------------------------------------------ Settings

function Show-KatsoSettings([string]$Intro = 'Katso will only ever talk to hosts inside these ranges. Leave a row blank to skip it.') {
    # I went with 8 plain rows instead of an editable grid because it's dead simple and can't get into a weird state
    $rows = ''
    for ($i = 0; $i -lt 8; $i++) {
        $rows += '<StackPanel Orientation="Horizontal" Margin="0,0,0,4"><TextBox x:Name="V{0}" Width="110" Margin="0,0,8,0"/><TextBox x:Name="R{0}" Width="240"/></StackPanel>' -f $i
    }
    $body = @"
<StackPanel Margin="14,12,14,10">
  <TextBlock x:Name="SetIntro" TextWrapping="Wrap" Margin="0,0,0,10"/>
  <GroupBox Header="Allowed networks">
    <StackPanel>
      <StackPanel Orientation="Horizontal" Margin="0,2,0,4"><TextBlock Text="Name" Width="118"/><TextBlock Text="IP range"/></StackPanel>
      $rows
      <TextBlock Foreground="{DynamicResource K_Muted}" Margin="0,4,0,0" TextWrapping="Wrap" Text="Name it anything (Office, VLAN 20, Servers). Ranges can look like 10.0.5.2-254, 10.0.5.2-10.0.5.254 or 10.0.5.0/24"/>
    </StackPanel>
  </GroupBox>
  <GroupBox Header="Intel AMT">
    <StackPanel>
      <DockPanel Margin="0,2,0,6"><TextBlock Text="AMT user name:" Width="100"/><TextBox x:Name="SetAmtUser" Width="160" HorizontalAlignment="Left"/></DockPanel>
      <CheckBox x:Name="SetTls" Content="Use TLS (port 16993 instead of 16992)"/>
    </StackPanel>
  </GroupBox>
  <GroupBox Header="App password (optional)">
    <StackPanel>
      <TextBlock x:Name="SetPwdState" TextWrapping="Wrap" Margin="0,2,0,6"/>
      <Button x:Name="SetPwdChange" Content="Set password..." HorizontalAlignment="Left"/>
    </StackPanel>
  </GroupBox>
  <DockPanel x:Name="SetPwdRow" Margin="0,4,0,0">
    <TextBlock Text="Katso password to save:" Width="140"/>
    <PasswordBox x:Name="SetPwd"/>
  </DockPanel>
  <TextBlock x:Name="SetErr" Foreground="{DynamicResource K_Err}" FontWeight="Bold" TextWrapping="Wrap" Margin="0,8,0,0"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
    <Button x:Name="SetSave" Content="Save" IsDefault="True"/>
    <Button x:Name="SetCancel" Content="Cancel" IsCancel="True" Margin="0"/>
  </StackPanel>
</StackPanel>
"@
    $d = New-Win95Window -Title 'Katso Settings' -Body $body -Width 440 -Height 680 -Dialog
    $d.FindName('SetIntro').Text = $Intro
    $cfgNow = Get-KatsoConfig
    $cur = @($cfgNow.Scopes)
    for ($i = 0; $i -lt [math]::Min(8, $cur.Count); $i++) {
        $d.FindName("V$i").Text = [string]$cur[$i].Label
        $d.FindName("R$i").Text = $cur[$i].Range
    }
    $d.FindName('SetTls').IsChecked = [bool]$cfgNow.AmtUseTls
    $d.FindName('SetAmtUser').Text = $cfgNow.AmtUser
    # I park this on script scope so the button handler below can reach it without a closure
    $script:SettingsRefresh = {
        param($w)
        if (Test-KatsoPasswordSet) {
            $w.FindName('SetPwdState').Text = 'A password is set, Katso asks for it on start and before saving settings.'
            $w.FindName('SetPwdChange').Content = 'Change or remove...'
            $w.FindName('SetPwdRow').Visibility = 'Visible'
        } else {
            $w.FindName('SetPwdState').Text = 'No password set, Katso opens straight away. Set one if other people can reach this PC.'
            $w.FindName('SetPwdChange').Content = 'Set password...'
            $w.FindName('SetPwdRow').Visibility = 'Collapsed'
        }
    }
    & $script:SettingsRefresh $d
    $d.Tag = $false
    $d.FindName('SetCancel').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).Close() })
    $d.FindName('SetPwdChange').Add_Click({ param($s, $e)
        $w = [Windows.Window]::GetWindow($s)
        Invoke-Safe { Show-KatsoPasswordDialog -Owner $w }
        & $script:SettingsRefresh $w
    })
    $d.FindName('SetSave').Add_Click({ param($s, $e)
        $w = [Windows.Window]::GetWindow($s)
        try {
            $list = @()
            for ($i = 0; $i -lt 8; $i++) {
                $v = $w.FindName("V$i").Text.Trim(); $rg = $w.FindName("R$i").Text.Trim()
                if (-not $v -and -not $rg) { continue }
                if (-not $rg) { throw "Row $($i + 1) needs an IP range." }
                if (-not $v) { $v = "Network $($i + 1)" }
                $list += [pscustomobject]@{ Label = $v; Range = $rg }
            }
            [void](Save-KatsoSettings -Scopes $list -AmtUseTls ([bool]$w.FindName('SetTls').IsChecked) -AmtUser $w.FindName('SetAmtUser').Text -Password $w.FindName('SetPwd').SecurePassword)
            $w.Tag = $true
            $w.Close()
        } catch {
            $w.FindName('SetErr').Text = Get-InnerMessage $_
            $w.FindName('SetPwd').Clear()
        }
    })
    if ($script:W -and $script:W.IsVisible) { $d.Owner = $script:W; $d.WindowStartupLocation = 'CenterOwner' }
    [void]$d.ShowDialog()
    if ($d.Tag) {
        Update-ScopeLabels
        # I reload the library here so hosts outside the new scope disappear from view, they're still in the file though
        $script:LibAll = @(Get-KatsoLibrary); Show-Library
        Set-Status ('Settings saved. Katso now only works inside: ' + ((Get-KatsoScopeText) -join ', '))
    }
}

function Show-KatsoPasswordDialog($Owner) {
    $body = @'
<StackPanel Margin="14,12,14,10">
  <TextBlock TextWrapping="Wrap" Margin="0,0,0,10" Text="Katso only stores a salted hash of this password for your Windows account. Leave the new password empty to turn the lock off."/>
  <DockPanel x:Name="PwCurRow" Margin="0,0,0,6"><TextBlock Text="Current password:" Width="120"/><PasswordBox x:Name="PwCur"/></DockPanel>
  <DockPanel Margin="0,0,0,6"><TextBlock Text="New password:" Width="120"/><PasswordBox x:Name="PwNew"/></DockPanel>
  <DockPanel Margin="0,0,0,6"><TextBlock Text="Type it again:" Width="120"/><PasswordBox x:Name="PwNew2"/></DockPanel>
  <TextBlock x:Name="PwErr" Foreground="{DynamicResource K_Err}" FontWeight="Bold" TextWrapping="Wrap" Margin="0,4,0,0"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
    <Button x:Name="PwOk" Content="OK" IsDefault="True"/>
    <Button x:Name="PwCancel" Content="Cancel" IsCancel="True" Margin="0"/>
  </StackPanel>
</StackPanel>
'@
    $d = New-Win95Window -Title 'Katso password' -Body $body -Width 400 -Height 250 -Dialog
    if (-not (Test-KatsoPasswordSet)) { $d.FindName('PwCurRow').Visibility = 'Collapsed' }
    $d.FindName('PwCancel').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).Close() })
    $d.FindName('PwOk').Add_Click({ param($s, $e)
        $w = [Windows.Window]::GetWindow($s)
        try {
            $n1 = $w.FindName('PwNew').SecurePassword; $n2 = $w.FindName('PwNew2').Password
            if ($w.FindName('PwNew').Password -cne $n2) { throw "The two new passwords don't match." }
            if ($n1.Length -eq 0 -and -not (Confirm-Katso 'Turn the Katso password off? Anyone who can open Katso on this PC will get straight in.')) { return }
            $msg = Set-KatsoPassword -CurrentPassword $w.FindName('PwCur').SecurePassword -NewPassword $n1
            Set-Status $msg
            $w.Close()
        } catch { $w.FindName('PwErr').Text = Get-InnerMessage $_ }
    })
    if ($Owner) { $d.Owner = $Owner; $d.WindowStartupLocation = 'CenterOwner' }
    [void]$d.ShowDialog()
}

$c.BtnSettings.Add_Click({ Invoke-Safe { Show-KatsoSettings } })

# I pop Settings open when no networks are set up yet, so nothing gets scanned until you've said where Katso may go
$script:W.Add_ContentRendered({
    if (@((Get-KatsoConfig).Scopes).Count -eq 0) {
        Invoke-Safe { Show-KatsoSettings 'Welcome! Add the networks Katso is allowed to work in (name + IP range). Katso will never touch anything outside them.' }
    }
})

# I flip every colour in place so dark mode kicks in instantly, no restart needed
function Update-ThemeButton { $c.BtnTheme.Content = if ($script:ThemeName -eq 'Dark') { 'Light mode' } else { 'Dark mode' } }
$c.BtnTheme.Add_Click({ Invoke-Safe {
    $script:ThemeName = if ($script:ThemeName -eq 'Dark') { 'Light' } else { 'Dark' }
    Set-KatsoTheme $script:W
    Set-KatsoPref -Name 'Theme' -Value $script:ThemeName
    Update-ThemeButton
} })
Update-ThemeButton

#endregion

#region ------------------------------------------------------------ Library events

try { $script:LibAll = @(Get-KatsoLibrary); Show-Library } catch { }

$c.BtnScan.Add_Click({ Invoke-Safe {
    Start-KatsoJob -Command 'Invoke-KatsoScan' -Params @{} -Busy ('Scanning ' + ((Get-KatsoScopeText) -join ', ')) -OnDone {
        param($r, $err, $st)
        if (Show-JobError $err) { return }
        $script:LibAll = @($r); Show-Library
    }
} })

$c.BtnHostScan.Add_Click({ Invoke-Safe {
    if (-not @($script:LibAll | Where-Object { $_.Online }).Count) { throw 'Run a network scan first so Katso knows which hosts are online.' }
    Start-KatsoJob -Command 'Invoke-KatsoServiceScan' -Params @{} -Busy 'Read-only service scan (ports, IPMI, web pages)' -OnDone {
        param($r, $err, $st)
        if (Show-JobError $err) { return }
        $script:LibAll = @($r); Show-Library
    }
} })

$c.BtnEnrich.Add_Click({ Invoke-Safe {
    if (-not @($script:LibAll | Where-Object { $_.Online }).Count) { throw 'Run a network scan first so Katso knows which hosts are online.' }
    Start-KatsoJob -Command 'Invoke-KatsoEnrich' -Params @{} -Busy 'Reading model, serial, user and MAC from online PCs' -OnDone {
        param($r, $err, $st)
        if (Show-JobError $err) { return }
        $script:LibAll = @($r); Show-Library
    }
} })

$c.BtnExport.Add_Click({ Invoke-Safe {
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Filter = 'CSV file (*.csv)|*.csv'; $dlg.FileName = 'katso-library-{0:yyyyMMdd}.csv' -f (Get-Date)
    if ($dlg.ShowDialog($script:W)) {
        $script:LibAll | Select-Object Name, IP, Network, Online, Kind, Services, Web, User, Model, Serial, OS, MAC, AMT, FirstSeen, LastSeen |
            Export-Csv -LiteralPath $dlg.FileName -NoTypeInformation -Encoding UTF8
        Set-Status "Library exported to $($dlg.FileName)."
    }
} })

$c.BtnLog.Add_Click({ Invoke-Safe {
    $log = Join-Path (Get-KatsoDataDir) 'katso.log'
    if (-not (Test-Path -LiteralPath $log)) { throw 'Nothing has been logged yet.' }
    Start-Process notepad.exe -ArgumentList "`"$log`""
} })

$c.BtnAbout.Add_Click({
    Show-Win95Dialog -Title 'About Katso' -Icon info -Text ("Katso helpdesk toolkit 2.0 - made by CD`n" +
        "Open source, MIT licensed.`n`n" +
        "Works only on: $((Get-KatsoScopeText) -join ', ').`n" +
        "Uses your own Windows rights ($RunningAs). Never deletes anything.`n" +
        "Intel AMT user: $((Get-KatsoConfig).AmtUser) (password asked in the AMT tab, never saved).`n`n" +
        "Library and activity log: $(Get-KatsoDataDir)") | Out-Null
})

$c.TxtFilter.Add_TextChanged({ Show-Library })

$c.GridLib.Add_SelectionChanged({
    $sel = $c.GridLib.SelectedItem
    if ($sel) {
        $c.TxtTarget.Text = if ($sel.Name) { $sel.Name } else { $sel.IP }
    }
})

$c.TxtTarget.Add_TextChanged({ $c.LblTarget.Text = '' })

$c.BtnCheck.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $r = Resolve-KatsoTarget $t
    $c.LblTarget.Text = "$($r.IP) - $($r.Network)"
    $c.Tabs.SelectedIndex = 7
    Start-KatsoJob -Command 'Test-KatsoConnectivity' -Params @{ ComputerName = $t } -Busy "Checking $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Grid $c.GridTool $r }
} })

#endregion

#region ------------------------------------------------------------ Overview / diagnostics

$c.BtnDiag.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $c.TxtReport.Text = "Scanning $t ... this can take up to a minute (event log read)."
    Start-KatsoJob -Command 'Get-KatsoHealthReport' -Params @{ ComputerName = $t } -Busy "Diagnostic scan of $t" -OnDone {
        param($r, $err, $st)
        if ($err) { $c.TxtReport.Text = "Scan failed: $err"; return }
        $c.TxtReport.Text = ($r -join "`r`n")
    }
} })

$c.BtnCopyReport.Add_Click({ if ($c.TxtReport.Text) { [Windows.Clipboard]::SetText($c.TxtReport.Text); Set-Status 'Report copied to the clipboard.' } })

#endregion

#region ------------------------------------------------------------ Task manager

function Show-Proc { Set-Grid $c.GridProc (Select-Filtered $script:ProcAll $c.TxtProcFilter.Text) }
function Update-Proc([string]$t) {
    Start-KatsoJob -Command 'Get-KatsoProcess' -Params @{ ComputerName = $t } -Busy "Reading processes on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; $script:ProcAll = $r; Show-Proc }
}
$c.BtnProcRefresh.Add_Click({ Invoke-Safe { Update-Proc (Get-Target) } })
$c.TxtProcFilter.Add_TextChanged({ Show-Proc })
$c.BtnProcKill.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $p = $c.GridProc.SelectedItem
    if (-not $p) { throw 'Select a process first.' }
    if (-not (Confirm-Katso "End $($p.Name) (PID $($p.PID)) on ${t}?`n`nUnsaved work in that program will be lost.")) { return }
    Start-KatsoJob -Command 'Stop-KatsoProcess' -Params @{ ComputerName = $t; ProcessId = [int]$p.PID } -Busy "Ending $($p.Name) on $t" -State $t -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r"; Update-Proc $st }
} })

$c.BtnProcRestart.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $p = $c.GridProc.SelectedItem
    if (-not $p) { throw 'Select a process first.' }
    if (-not (Confirm-Katso "Restart $($p.Name) (PID $($p.PID)) on ${t}?`n`nKatso ends it, then starts the same program again for the same user. Unsaved work in it will be lost.")) { return }
    Start-KatsoJob -Command 'Restart-KatsoProcess' -Params @{ ComputerName = $t; ProcessId = [int]$p.PID } -Busy "Restarting $($p.Name) on $t" -State $t -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r"; Update-Proc $st }
} })

#endregion

#region ------------------------------------------------------------ Services

function Show-Svc { Set-Grid $c.GridSvc (Select-Filtered $script:SvcAll $c.TxtSvcFilter.Text) }
function Update-Svc([string]$t) {
    Start-KatsoJob -Command 'Get-KatsoService' -Params @{ ComputerName = $t } -Busy "Reading services on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; $script:SvcAll = $r; Show-Svc }
}
function Invoke-SvcAction([string]$Action) {
    $t = Get-Target
    $s = $c.GridSvc.SelectedItem
    if (-not $s) { throw 'Select a service first.' }
    if ($Action -ne 'Start' -and -not (Confirm-Katso "$Action the service '$($s.'Display Name')' on ${t}?")) { return }
    Start-KatsoJob -Command 'Set-KatsoServiceState' -Params @{ ComputerName = $t; Name = $s.Name; Action = $Action } -Busy "$Action $($s.Name) on $t" -State $t -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r"; Update-Svc $st }
}
$c.BtnSvcRefresh.Add_Click({ Invoke-Safe { Update-Svc (Get-Target) } })
$c.TxtSvcFilter.Add_TextChanged({ Show-Svc })
$c.BtnSvcStart.Add_Click({ Invoke-Safe { Invoke-SvcAction 'Start' } })
$c.BtnSvcStop.Add_Click({ Invoke-Safe { Invoke-SvcAction 'Stop' } })
$c.BtnSvcRestart.Add_Click({ Invoke-Safe { Invoke-SvcAction 'Restart' } })

#endregion

#region ------------------------------------------------------------ Users

function Update-Usr([string]$t) {
    Start-KatsoJob -Command 'Get-KatsoSession' -Params @{ ComputerName = $t } -Busy "Querying users on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }
        Set-Grid $c.GridUsr $r
        if (-not $r.Count) { Set-Status 'Nobody is signed in.' } }
}
$c.BtnUsrRefresh.Add_Click({ Invoke-Safe { Update-Usr (Get-Target) } })
$c.BtnUsrLogoff.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $u = $c.GridUsr.SelectedItem
    if (-not $u) { throw 'Query users, then select the session to log off.' }
    if (-not (Confirm-Katso "Log off $($u.User) (session $($u.ID)) on ${t}?`n`nAny unsaved work in that session will be lost.")) { return }
    Start-KatsoJob -Command 'Invoke-KatsoLogoff' -Params @{ ComputerName = $t; SessionId = [int]$u.ID } -Busy "Logging off $($u.User) on $t" -State $t -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r"; Update-Usr $st }
} })
$c.BtnMsg.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $text = $c.TxtMsg.Text.Trim()
    if (-not $text) { throw 'Type a message first.' }
    $sid = if ($c.GridUsr.SelectedItem) { [string]$c.GridUsr.SelectedItem.ID } else { '*' }
    Start-KatsoJob -Command 'Send-KatsoMessage' -Params @{ ComputerName = $t; SessionId = $sid; Text = $text } -Busy "Sending message to $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r" }
} })

#endregion

#region ------------------------------------------------------------ Disks and software

$c.BtnDiskRefresh.Add_Click({ Invoke-Safe {
    $t = Get-Target
    Start-KatsoJob -Command 'Get-KatsoDisk' -Params @{ ComputerName = $t } -Busy "Checking disks on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Grid $c.GridDisk $r }
} })

function Show-Sw { Set-Grid $c.GridSw (Select-Filtered $script:SwAll $c.TxtSwFilter.Text) }
function Start-SwJob([string]$Command, [string]$What) {
    $t = Get-Target
    Start-KatsoJob -Command $Command -Params @{ ComputerName = $t } -Busy "Reading $What on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; $script:SwAll = $r; Show-Sw }
}
$c.BtnSw.Add_Click({ Invoke-Safe { Start-SwJob 'Get-KatsoSoftware' 'installed programs' } })
$c.BtnKb.Add_Click({ Invoke-Safe { Start-SwJob 'Get-KatsoHotfix' 'Windows updates' } })
$c.BtnPrn.Add_Click({ Invoke-Safe { Start-SwJob 'Get-KatsoPrinter' 'printers' } })
$c.TxtSwFilter.Add_TextChanged({ Show-Sw })

#endregion

#region ------------------------------------------------------------ Intel AMT

function Start-AmtPower([string]$Operation, [string]$Label, [bool]$Confirm) {
    $t = Get-Target
    $pw = Get-AmtPassword
    if ($Confirm -and -not (Confirm-Katso "$Label $t through Intel AMT?`n`nThis acts like the power button: unsaved work can be lost.")) { return }
    Add-AmtLog "$Label -> $t ..."
    Start-KatsoJob -Command 'Invoke-KatsoAmtPower' -Params @{ ComputerName = $t; Password = $pw; Operation = $Operation } -Busy "AMT $Label on $t" -OnDone {
        param($r, $err, $st) if ($err) { Add-AmtLog "FAILED: $err"; return }; Add-AmtLog "$r" }
}
$c.BtnAmtState.Add_Click({ Invoke-Safe {
    $t = Get-Target; $pw = Get-AmtPassword
    Add-AmtLog "Asking $t for its power state ..."
    Start-KatsoJob -Command 'Get-KatsoAmtPowerState' -Params @{ ComputerName = $t; Password = $pw } -Busy "AMT power state of $t" -OnDone {
        param($r, $err, $st) if ($err) { Add-AmtLog "FAILED: $err"; return }; Add-AmtLog "$r" }
} })
$c.BtnAmtOn.Add_Click({ Invoke-Safe { Start-AmtPower 'PowerOn' 'Power on' $false } })
$c.BtnAmtShutdown.Add_Click({ Invoke-Safe { Start-AmtPower 'Shutdown' 'Gracefully shut down' $true } })
$c.BtnAmtRestart.Add_Click({ Invoke-Safe { Start-AmtPower 'Restart' 'Gracefully restart' $true } })
$c.BtnAmtReset.Add_Click({ Invoke-Safe { Start-AmtPower 'Reset' 'Hard reset' $true } })
$c.BtnAmtCycle.Add_Click({ Invoke-Safe { Start-AmtPower 'PowerCycle' 'Power cycle' $true } })
$c.BtnAmtOff.Add_Click({ Invoke-Safe { Start-AmtPower 'PowerOff' 'Hard power off' $true } })
$c.BtnAmtWeb.Add_Click({ Invoke-Safe {
    $u = Get-KatsoAmtWebUrl (Get-Target)
    Add-AmtLog "Opening $u (log in as admin)"
    Start-Process $u
} })

#endregion

#region ------------------------------------------------------------ Run as / Install

function Show-RunAsDialog {
    $body = @'
<StackPanel Margin="14,12,14,10">
  <TextBlock TextWrapping="Wrap" Text="Start another Katso window using a different domain account. Windows asks for that account's password in a console window, Katso never sees it." Margin="0,0,0,10"/>
  <DockPanel Margin="0,0,0,8">
    <TextBlock Text="Account:" Width="70"/>
    <TextBox x:Name="RaUser"/>
  </DockPanel>
  <CheckBox x:Name="RaNet" Content="Network only (recommended, like runas /netonly)" IsChecked="True" Margin="70,0,0,0"/>
  <TextBlock x:Name="RaErr" Foreground="{DynamicResource K_Err}" FontWeight="Bold" TextWrapping="Wrap" Margin="0,8,0,0"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
    <Button x:Name="RaOk" Content="OK" IsDefault="True"/>
    <Button x:Name="RaCancel" Content="Cancel" IsCancel="True" Margin="0"/>
  </StackPanel>
</StackPanel>
'@
    $d = New-Win95Window -Title 'Run Katso as...' -Body $body -Width 420 -Height 230 -Dialog
    $d.FindName('RaUser').Text = $c.TxtSshUser.Text
    $d.FindName('RaCancel').Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).Close() })
    $d.FindName('RaOk').Add_Click({ param($s, $e)
        $w = [Windows.Window]::GetWindow($s)
        try {
            $cmd = Get-KatsoRunAsCommand -Account $w.FindName('RaUser').Text -FullLogon:(-not $w.FindName('RaNet').IsChecked)
            Set-KatsoPref -Name 'SshUser' -Value $w.FindName('RaUser').Text.Trim()
            Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Arguments
            $w.Close()
        } catch { $w.FindName('RaErr').Text = Get-InnerMessage $_ }
    })
    $d.Owner = $script:W; $d.WindowStartupLocation = 'CenterOwner'
    [void]$d.ShowDialog()
}
$c.BtnRunAs.Add_Click({ Invoke-Safe { Show-RunAsDialog } })

$c.BtnInstBrowse.Add_Click({ Invoke-Safe {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'Installers (*.bat;*.cmd;*.msi)|*.bat;*.cmd;*.msi'
    if ($dlg.ShowDialog($script:W)) { $c.TxtInstPath.Text = $dlg.FileName }
} })

$c.BtnInstRun.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $cmd = Get-KatsoSshInstallCommand -ComputerName $t -Account $c.TxtSshUser.Text -InstallerPath $c.TxtInstPath.Text
    if (-not (Confirm-Katso "Run $($c.TxtInstPath.Text) on $t as $($c.TxtSshUser.Text.Trim())?`n`nA console opens and asks for the password.")) { return }
    Set-KatsoPref -Name 'SshUser' -Value $c.TxtSshUser.Text.Trim()
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Arguments
    Set-Status "SSH install started on $t, follow along in the console window."
} })

$c.BtnSshShell.Add_Click({ Invoke-Safe {
    $t = Get-Target
    $cmd = Get-KatsoSshInstallCommand -ComputerName $t -Account $c.TxtSshUser.Text -ShellOnly
    Set-KatsoPref -Name 'SshUser' -Value $c.TxtSshUser.Text.Trim()
    Start-Process -FilePath $cmd.Exe -ArgumentList $cmd.Arguments
} })

#endregion

#region ------------------------------------------------------------ Tools

$c.BtnRdp.Add_Click({ Invoke-Safe { $r = Resolve-KatsoTarget (Get-Target); Start-Process mstsc.exe -ArgumentList "/v:$($r.Name)" } })
$c.BtnMsra.Add_Click({ Invoke-Safe { $r = Resolve-KatsoTarget (Get-Target); Start-Process msra.exe -ArgumentList "/offerra $($r.Name)" } })
$c.BtnCompMgmt.Add_Click({ Invoke-Safe { $r = Resolve-KatsoTarget (Get-Target); Start-Process mmc.exe -ArgumentList "compmgmt.msc /computer:\\$($r.Name)" } })
$c.BtnEvt.Add_Click({ Invoke-Safe { $r = Resolve-KatsoTarget (Get-Target); Start-Process eventvwr.exe -ArgumentList $r.Name } })
$c.BtnShare.Add_Click({ Invoke-Safe { $r = Resolve-KatsoTarget (Get-Target); Start-Process explorer.exe -ArgumentList "\\$($r.Name)\c$" } })

$c.BtnGp.Add_Click({ Invoke-Safe {
    $t = Get-Target
    Start-KatsoJob -Command 'Invoke-KatsoGpUpdate' -Params @{ ComputerName = $t } -Busy "Group Policy update on $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r" }
} })
$c.BtnRestart.Add_Click({ Invoke-Safe {
    $t = Get-Target
    if (-not (Confirm-Katso "Restart $t in 2 minutes?`n`nThe signed-in user gets a warning to save their work.")) { return }
    Start-KatsoJob -Command 'Invoke-KatsoRestart' -Params @{ ComputerName = $t; DelaySeconds = 120 } -Busy "Scheduling restart of $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r" }
} })
$c.BtnRestartCancel.Add_Click({ Invoke-Safe {
    $t = Get-Target
    Start-KatsoJob -Command 'Invoke-KatsoRestart' -Params @{ ComputerName = $t; Cancel = $true } -Busy "Cancelling restart of $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Status "$r" }
} })
$c.BtnWol.Add_Click({ Invoke-Safe {
    $t = $c.TxtTarget.Text.Trim()
    $e = Get-LibEntry $t
    if (-not $e -or -not $e.MAC) { throw "Katso doesn't know the MAC address of '$t' yet. Run 'Get PC details' while it is switched on, then Wake-on-LAN works later." }
    Set-Status (Send-KatsoWakeOnLan -MAC $e.MAC -IP $e.IP)
} })
$c.BtnPorts.Add_Click({ Invoke-Safe {
    $t = Get-Target
    Start-KatsoJob -Command 'Test-KatsoConnectivity' -Params @{ ComputerName = $t } -Busy "Checking $t" -OnDone {
        param($r, $err, $st) if (Show-JobError $err) { return }; Set-Grid $c.GridTool $r }
} })

#endregion

$script:W.Add_Closed({
    $script:Timer.Stop()
    if ($script:SigTimer) { $script:SigTimer.Stop() }
    try { $script:Pool.Close(); $script:Pool.Dispose() } catch { }
    Write-KatsoLog 'Closed'
})

$script:W.Dispatcher.Add_UnhandledException({ param($s, $e)
    $e.Handled = $true
    try { Show-Win95Dialog -Title 'Katso' -Text $e.Exception.Message -Icon error | Out-Null } catch { }
})
try {
    [void]$script:W.ShowDialog()
} catch {
    # I include where it blew up this time so the next screenshot tells me exactly what to fix
    $e = $_.Exception; $msgs = @()
    while ($e) { $msgs += $e.Message; $last = $e; $e = $e.InnerException }
    $where = (($last.StackTrace -split "`n") | Select-Object -First 6) -join "`n"
    Stop-KatsoStartup ("Katso hit a problem while drawing the main window:`n" + ($msgs -join "`n") + "`n`n" + $where)
}
