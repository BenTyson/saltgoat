import { View, Text, Pressable, Linking, type StyleProp, type ViewStyle } from 'react-native';
import { getAccessNotice } from '@saltgoat/shared/data/accessNotices';
import { colors } from '@/lib/theme/colors';

interface AccessNoticeProps {
	peakSlug: string;
	style?: StyleProp<ViewStyle>;
}

export function AccessNotice({ peakSlug, style }: AccessNoticeProps) {
	const notice = getAccessNotice(peakSlug);
	if (!notice) return null;

	return (
		<View
			accessibilityRole="alert"
			style={[
				{
					backgroundColor: '#fef2f2',
					borderColor: colors.semantic.danger,
					borderWidth: 1,
					borderRadius: 12,
					padding: 16
				},
				style
			]}>
			<Text style={{ fontFamily: 'Inter-SemiBold', fontSize: 16, color: colors.light.textPrimary }}>
				{notice.title}
			</Text>
			<Text style={{ fontFamily: 'Inter', fontSize: 14, color: colors.light.textPrimary, marginTop: 4 }}>
				{notice.body}
			</Text>
			<Pressable accessibilityRole="link" onPress={() => Linking.openURL(notice.sourceUrl)}>
				<Text
					style={{
						fontFamily: 'Inter',
						fontSize: 12,
						color: colors.light.textSecondary,
						textDecorationLine: 'underline',
						marginTop: 8
					}}>
					Source: {notice.sourceName}
				</Text>
			</Pressable>
		</View>
	);
}
