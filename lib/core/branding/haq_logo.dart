const haqLogoOnLight = 'assets/branding/haq_logo_transparent.png';
const haqLogoOnDark = 'assets/branding/haq_logo_light.png';

String haqLogoAsset({required bool darkBackground}) =>
    darkBackground ? haqLogoOnDark : haqLogoOnLight;
