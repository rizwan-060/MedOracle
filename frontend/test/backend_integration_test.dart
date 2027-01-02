import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:medoracle/core/auth/auth_provider.dart';
import 'package:medoracle/core/network/api_client.dart';
import 'package:medoracle/features/assessment/providers/assessment_session_provider.dart';
import 'package:medoracle/features/assessment/screens/assessment_ai_reasoning_consensus_screen.dart';
import 'package:medoracle/features/assessment/screens/assessment_primary_finding_screen.dart';
import 'package:medoracle/features/assessment/screens/rs2_trajectory_what_if_screen.dart';
import 'package:medoracle/features/dashboard/providers/dashboard_providers.dart';
import 'package:medoracle/features/doctors/screens/doctor_recommendation_screen.dart';
import 'package:medoracle/features/intake/providers/as4_labs_vitals_provider.dart';
import 'package:medoracle/features/simulation/providers/simulation_providers.dart';

void main() {
  group('MedOracle Frontend-Backend Integration', () {
    test('AuthController login, token refresh on 401, and logout', () async {
      var meCalls = 0;
      final mockClient = MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'acc-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/refresh') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'acc-2',
              'refresh_token': 'ref-2',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          meCalls++;
          if (meCalls == 1) {
            return http.Response(
              jsonEncode(<String, dynamic>{'detail': 'Token expired'}),
              401,
            );
          }
          expect(req.headers['Authorization'], 'Bearer acc-2');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'user-1',
              'email': 'aisha@medoracle.ai',
              'full_name': 'Aisha Khan',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'aisha@medoracle.ai',
            password: 'Password123!',
          );
      expect(ok, isTrue);
      final authState = container.read(authControllerProvider);
      expect(authState.isAuthenticated, isTrue);
      expect(authState.accessToken, 'acc-2');
      expect(authState.user?.fullName, 'Aisha Khan');
      expect(container.read(dashboardUserProvider).firstName, 'Aisha');

      container.read(authControllerProvider.notifier).logout();
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(container.read(dashboardUserProvider).firstName, 'there');
      expect(container.read(latestRiskResultProvider), isNull);
      expect(container.read(recentAssessmentsProvider), isEmpty);
    });

    test('Full intake submission updates assessment, dashboard, and doctors',
        () async {
      final calledEndpoints = <String>[];
      final mockClient = MockClient((http.Request req) async {
        calledEndpoints.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'u-1',
              'email': 'patient@medoracle.ai',
              'full_name': 'Bilal Ahmed',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/medical-history/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'mh-1'}), 200);
        }
        if (req.url.path == '/api/v1/symptoms/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'sym-1'}), 201);
        }
        if (req.url.path == '/api/v1/laboratory/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'lab-1'}), 201);
        }
        if (req.url.path == '/api/v1/analysis/run') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'session_id': 'sess-run-1',
              'status': 'completed',
              'urgency_level': 'urgent',
              'consensus_score': 78.5,
              'patient_assessment': <String, dynamic>{
                'user_id': 'u-1',
                'patient_age': 45,
                'patient_gender': 'male',
                'cardiovascular': <String, dynamic>{'risk_percentage': 31.4},
                'diabetes': <String, dynamic>{'risk_percentage': 18.2},
                'clinical_summary': 'Elevated cardiometabolic profile.',
              },
              'consensus_verdict': <String, dynamic>{
                'primary_condition': 'Elevated Cardiovascular Risk',
              },
              'disease_trajectory': <String, dynamic>{
                'forecast_id': 'fc-1',
                'overall_direction': 'stable',
              },
              'doctor_recommendations': <Map<String, dynamic>>[
                <String, dynamic>{
                  'distance_km': null,
                  'name': 'Dr. Tariq Mahmood',
                  'specialty': 'Cardiologist',
                  'hospital_clinic': 'Heart Care Clinic',
                  'city': 'Lahore',
                  'area': 'Jail Road',
                  'experience_years': 14,
                  'available_days': <String>['Mon', 'Wed'],
                  'is_available': true,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).login(
            email: 'patient@medoracle.ai',
            password: 'Password123!',
          );

      container.read(as4LabsProvider.notifier).setBloodField(0, '5.8');

      final ok = await container
          .read(assessmentSessionProvider.notifier)
          .submitFullIntakeAndAssess();
      expect(ok, isTrue);

      expect(calledEndpoints, containsAll(<String>[
        'PUT /api/v1/medical-history/',
        'POST /api/v1/symptoms/',
        'POST /api/v1/laboratory/',
        'POST /api/v1/analysis/run',
      ]));

      final session = container.read(assessmentSessionProvider);
      expect(session.cardiovascularRiskPercent, 31.4);
      expect(session.doctors.length, 1);
      expect(session.doctors.first.name, 'Dr. Tariq Mahmood');
      expect(session.doctors.first.distanceLabel, 'Jail Road, Lahore');

      final latestRisk = container.read(latestRiskResultProvider);
      expect(latestRisk?.score, 31);
      expect(container.read(recentAssessmentsProvider).first.title,
          'Multi-Model Risk Assessment');
    });

    testWidgets(
        'Explainable AI, Primary Finding, and Trajectory render live consensus bundle',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mockClient = MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'u-2',
              'email': 'live@medoracle.ai',
              'full_name': 'Zara Malik',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/medical-history/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'mh-2'}), 200);
        }
        if (req.url.path == '/api/v1/symptoms/') {
          return http.Response(jsonEncode(<String, dynamic>{'id': 'sym-2'}), 201);
        }
        if (req.url.path == '/api/v1/analysis/run') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'session_id': 'sess-live-42',
              'status': 'completed',
              'urgency_level': 'moderate',
              'consensus_score': 76.4,
              'recommended_specialty': 'Endocrinology',
              'patient_assessment': <String, dynamic>{
                'cardiovascular': <String, dynamic>{'risk_percentage': 14.2},
                'diabetes': <String, dynamic>{'risk_percentage': 27.6},
              },
              'consensus_verdict': <String, dynamic>{
                'primary_diagnoses': <String>['prediabetes_risk'],
                'resolution_summary':
                    'Live consensus points to elevated glycemic risk.',
              },
              'agent_outputs': <Map<String, dynamic>>[
                <String, dynamic>{
                  'agent_role': 'symptom_specialist',
                  'confidence': 82.0,
                  'findings': 'Reported fatigue and increased thirst.',
                  'reasoning_chain': <String>['Post-meal fatigue'],
                  'evidence': <String>['Fatigue: 7 days'],
                  'challenges': <String>[],
                },
                <String, dynamic>{
                  'agent_role': 'laboratory_specialist',
                  'confidence': 90.0,
                  'findings': 'Elevated HbA1c and fasting glucose.',
                  'reasoning_chain': <String>['HbA1c 6.2%'],
                  'evidence': <String>['HbA1c: 6.2%'],
                  'challenges': <String>[],
                },
              ],
              'debate_summary': <String, dynamic>{
                'contradiction_result': <String, dynamic>{
                  'contradictions': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'description':
                          'Could fatigue reflect poor sleep rather than glycemic drift?',
                    },
                  ],
                },
              },
              'reasoning_graph': <String, dynamic>{
                'nodes': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'n1',
                    'label': 'Fatigue (7d)',
                    'type': 'symptom',
                  },
                  <String, dynamic>{
                    'id': 'n2',
                    'label': 'HbA1c 6.2%',
                    'type': 'lab',
                  },
                ],
                'edges': <Map<String, dynamic>>[],
              },
              'disease_trajectory': <String, dynamic>{
                'current_risk_percent': 14.2,
                'overall_direction': 'improving',
                'horizons': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'horizon_days': 365,
                    'projected_risk_percent': 11.0,
                  },
                ],
              },
              'counterfactuals': <Map<String, dynamic>>[
                <String, dynamic>{
                  'interventions_evaluated': <Map<String, dynamic>>[
                    <String, dynamic>{'intervention_type': 'physical_activity'},
                  ],
                  'horizon_comparisons': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'horizon_days': 365,
                      'baseline_risk_percent': 14.2,
                      'counterfactual_risk_percent': 9.4,
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).login(
            email: 'live@medoracle.ai',
            password: 'Password123!',
          );
      final ok = await container
          .read(assessmentSessionProvider.notifier)
          .submitFullIntakeAndAssess();
      expect(ok, isTrue);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: AssessmentMainFindingScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Prediabetes Risk'), findsOneWidget);
      expect(find.textContaining('Coronary Artery Disease'), findsNothing);
      expect(find.text('76.4%'), findsOneWidget);
      expect(find.text('Live consensus points to elevated glycemic risk.'),
          findsOneWidget);

      await tester.tap(find.text('Doctor to See'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Endocrinology'), findsWidgets);
      expect(find.text('Book endocrinology visit'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: FirstAssessmentScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('76.4% sure'), findsWidgets);
      expect(find.text('Fatigue (7d)'), findsOneWidget);
      expect(find.text('HbA1c 6.2%'), findsOneWidget);
      expect(
        find.text('Could fatigue reflect poor sleep rather than glycemic drift?'),
        findsOneWidget,
      );
      expect(find.textContaining('muscle strain'), findsNothing);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Rs2TrajectoryWhatIfScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your next 12 months'), findsOneWidget);
      expect(find.text('Moderate'), findsWidgets);
      expect(find.text('Tap a habit to add it'), findsOneWidget);
      expect(find.text('Pick a habit to start'), findsOneWidget);

      await tester.tap(find.text('Quit smoking'));
      await tester.pumpAndSettle();
      expect(find.text('Down from Moderate today'), findsOneWidget);
      expect(find.text('Save my plan'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DoctorRecommendationScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Find a Specialist'), findsOneWidget);
      expect(find.textContaining('Endocrinologist'), findsWidgets);
      expect(find.text('No verified specialists available yet'), findsOneWidget);
      expect(find.text('Dr. Sarah Khan, FCPS'), findsNothing);
    });

    test('Counterfactual simulation calls backend and updates risk projection',
        () async {
      final mockClient = MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/auth/login') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok-1',
              'refresh_token': 'ref-1',
              'token_type': 'bearer',
              'expires_in': 1800,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'id': 'u-1',
              'email': 'sim@medoracle.ai',
              'full_name': 'Sara Ali',
              'is_active': true,
              'is_verified': true,
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/counterfactual/simulate') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'scenario_id': 'sc-99',
              'horizon_comparisons': <Map<String, dynamic>>[
                <String, dynamic>{
                  'horizon_days': 365,
                  'baseline_risk_percent': 29.0,
                  'counterfactual_risk_percent': 17.0,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(mockClient),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).login(
            email: 'sim@medoracle.ai',
            password: 'Password123!',
          );
      container.read(lifestyleInputsProvider.notifier).setQuitSmoking(true);

      await container
          .read(counterfactualSimulationProvider.notifier)
          .simulateWithBackend();

      final simState = container.read(counterfactualSimulationProvider);
      expect(simState.scenarioId, 'sc-99');
      expect(simState.simulatedPercent, 17.0);

      final projection = container.read(riskProjectionProvider);
      expect(projection.baseline, 29);
      expect(projection.simulated, 17);
    });
  });
}

